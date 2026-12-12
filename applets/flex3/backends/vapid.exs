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

{:ok, _, _, _} =
  Exqlite.Basic.exec(conn, "create table if not exists subs (sub text primary key)")

prefix = Api.var("VAPID_PREFIX")
:persistent_term.put(:vapid_conn, conn)

defmodule Exports do
  @prefix prefix

  def add(sub) do
    sub = Jason.encode!(sub)

    case Exqlite.Basic.exec(conn(), "insert or ignore into subs (sub) values (?1)", [sub]) do
      {:ok, _, _, _} -> :ok
      other -> other
    end
  end

  def del(sub) do
    sub = Jason.encode!(sub)

    case Exqlite.Basic.exec(conn(), "delete from subs where sub = (?1)", [sub]) do
      {:ok, _, _, _} -> :ok
      other -> other
    end
  end

  def one(sub, title, icon), do: push(sub, message(title, icon))

  def all(title, icon) do
    msg = message(title, icon)

    case Exqlite.Basic.exec(conn(), "select sub from subs") do
      {:ok, _, %{rows: rows}, _} ->
        for [sub] <- rows, do: push(Jason.decode!(sub), msg)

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
