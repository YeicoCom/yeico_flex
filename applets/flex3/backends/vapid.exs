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

# endpoint is the key. del and a 410 delete that string, so the stored JSON does not have to match.
{:ok, _, _, _} =
  Exqlite.Basic.exec(conn, "create table if not exists subs2 (endpoint text primary key, sub text not null)")

prefix = Api.var("VAPID_PREFIX")
:persistent_term.put(:vapid_conn, conn)

defmodule Exports do
  @prefix prefix

  def add(%{"endpoint" => endpoint} = sub) when is_binary(endpoint) and endpoint != "" do
    sub = Jason.encode!(sub)

    case Exqlite.Basic.exec(conn(), "insert or replace into subs2 (endpoint, sub) values (?1, ?2)", [
           endpoint,
           sub
         ]) do
      {:ok, _, _, _} -> :ok
      other -> other
    end
  end

  def del(%{"endpoint" => endpoint}) when is_binary(endpoint) and endpoint != "" do
    case Exqlite.Basic.exec(conn(), "delete from subs2 where endpoint = ?1", [endpoint]) do
      {:ok, _, _, _} -> :ok
      other -> other
    end
  end

  def del(_sub), do: {:error, :noendpoint}

  def one(sub, title, icon) do
    msg = message(title, icon)
    spawn(fn -> push(sub, msg) end)
    :ok
  end

  def all(title, icon) do
    msg = message(title, icon)

    case Exqlite.Basic.exec(conn(), "select sub from subs2") do
      {:ok, _, %{rows: rows}, _} ->
        # one process per send, so one failure does not stop the rest
        for [sub] <- rows do
          spawn(fn -> push(Jason.decode!(sub), msg) end)
        end

        :ok

      other ->
        other
    end
  end

  defp conn, do: :persistent_term.get(:vapid_conn)

  defp message(title, icon) do
    %{title: title, options: %{icon: "#{@prefix}/#{icon}.png"}}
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
