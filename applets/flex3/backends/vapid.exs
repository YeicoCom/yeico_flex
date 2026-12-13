use Flex.Backend

IO.puts("installing...")

# https://github.com/elixir-lang/elixir/issues/13326 Waiting for lock on the build directory
# __ENV__.file -> ~/yeico_flex/applets/flex3/backends/vapid.exs
# web_push_elixir 0.8.0 still encrypts with aesgcm. web_push sends aes128gcm.
Mix.install([{:jason, "1.4.4"}, {:web_push, "0.1.0"}, {:exqlite, "0.33.1"}],
  system_env: %{ID: "#{__ENV__.file}/#{Api.name()}"}
)

Application.put_env(:web_push, :vapid,
  public_key: Api.var("VAPID_PUBKEY"),
  private_key: Api.var("VAPID_PRIVKEY"),
  subject: Api.var("VAPID_SUBJECT")
)

{:ok, _} = Finch.start_link(name: VapidFinch)

# conn is not a pid. It is a NIF resource, so nothing supervises it.
{:ok, conn} = Exqlite.Basic.open(Api.fpath("@home/#{Api.name()}.db3") |> Log.debug())

# subs stored the JSON as its key. subs2 stored plaintext before encryption.
# Drop both. subs3 only stores ciphertext.
{:ok, _, _, _} = Exqlite.Basic.exec(conn, "drop table if exists subs")
{:ok, _, _, _} = Exqlite.Basic.exec(conn, "drop table if exists subs2")

# endpoint is the key. del and a 410 delete that string, so the stored JSON does not have to match.
{:ok, _, _, _} =
  Exqlite.Basic.exec(conn, "create table if not exists subs3 (endpoint text primary key, sub text not null)")

prefix = Api.var("VAPID_PREFIX")
:persistent_term.put(:vapid_conn, conn)

# HKDF-SHA256 (RFC 5869), info "subs3", one block. This OTP has no :crypto.hkdf.
hkdf = fn ikm, info ->
  salt = <<0::256>>
  prk = :crypto.mac(:hmac, :sha256, salt, ikm)
  :crypto.mac(:hmac, :sha256, prk, info <> <<1>>)
end

key =
  Api.var("VAPID_PRIVKEY")
  |> String.trim()
  |> String.trim_trailing("=")
  |> Base.url_decode64!(padding: false)
  |> then(&hkdf.(&1, "subs3"))

defmodule Exports do
  @prefix prefix
  @key key

  def add(%{"endpoint" => endpoint} = sub) when is_binary(endpoint) and endpoint != "" do
    sub = seal(endpoint, Jason.encode!(sub))

    case Exqlite.Basic.exec(conn(), "insert or replace into subs3 (endpoint, sub) values (?1, ?2)", [
           endpoint,
           sub
         ]) do
      {:ok, _, _, _} -> :ok
      other -> other
    end
  end

  def del(%{"endpoint" => endpoint}) when is_binary(endpoint) and endpoint != "" do
    case Exqlite.Basic.exec(conn(), "delete from subs3 where endpoint = ?1", [endpoint]) do
      {:ok, _, _, _} -> :ok
      other -> other
    end
  end

  def del(_sub), do: {:error, :noendpoint}

  def one(sub, title, body, icon) do
    msg = message(title, body, icon)
    spawn(fn -> push(sub, msg) end)
    :ok
  end

  def one_sync(sub, title, body, icon) do
    push(sub, message(title, body, icon))
  end

  def all(title, body, icon) do
    msg = message(title, body, icon)

    case Exqlite.Basic.exec(conn(), "select endpoint, sub from subs3") do
      {:ok, _, %{rows: rows}, _} ->
        # one process per send, so one failure does not stop the rest
        for [endpoint, sub] <- rows do
          spawn(fn -> push(Jason.decode!(open(endpoint, sub)), msg) end)
        end

        :ok

      other ->
        other
    end
  end

  defp conn, do: :persistent_term.get(:vapid_conn)

  defp seal(endpoint, json) do
    iv = :crypto.strong_rand_bytes(12)
    {cipher, tag} = :crypto.crypto_one_time_aead(:aes_256_gcm, @key, iv, json, endpoint, true)
    Base.encode64(iv <> tag <> cipher)
  end

  defp open(endpoint, stored) do
    <<iv::binary-size(12), tag::binary-size(16), cipher::binary>> = Base.decode64!(stored)
    :crypto.crypto_one_time_aead(:aes_256_gcm, @key, iv, cipher, endpoint, tag, false)
  end

  defp message(title, body, icon) do
    %{title: title, options: %{body: body, icon: "#{@prefix}/#{icon}.png"}}
  end

  defp push(nil, _msg), do: {:error, :nosub}

  defp push(sub, msg) do
    with {:ok, subscription} <- WebPush.Subscription.from_map(sub) do
      case WebPush.send(subscription, msg, ttl: 60, finch: VapidFinch) do
        {:error, :gone} ->
          del(sub)
          {:error, :gone}

        other ->
          other
      end
    end
  end
end

Api.putcast!("backend:#{Api.name()}", true)
Log.debug("ready")
Api.sleep()
