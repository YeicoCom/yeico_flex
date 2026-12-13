defmodule Flex.Vapid do
  use Terminal.Live

  def build(opts \\ []) do
    name = Keyword.get(opts, :name) || "vapid"
    prefix = Keyword.get(opts, :prefix) || "/applets/flex3"
    config = Keyword.get(opts, :config) || "secret/#{name}.json"
    config = load_config(config)
    vars = build_vars(config, prefix)
    pubkey = config["publicKey"]
    node = "#{name}@localhost" |> String.to_atom()
    %{name: name, node: node, pubkey: pubkey, prefix: prefix, vars: vars}
  end

  def add(sub, node \\ :vapid@localhost) do
    :rpc.call(node, Exports, :add, [sub])
  end

  def del(sub, node \\ :vapid@localhost) do
    :rpc.call(node, Exports, :del, [sub])
  end

  def one(sub, title, body, icon, node \\ :vapid@localhost) do
    :rpc.call(node, Exports, :one, [sub, title, body, icon])
  end

  def one_sync(sub, title, body, icon, node \\ :vapid@localhost) do
    :rpc.call(node, Exports, :one_sync, [sub, title, body, icon])
  end

  def all(title, body, icon, node \\ :vapid@localhost) do
    :rpc.call(node, Exports, :all, [title, body, icon])
  end

  defp load_config(path) do
    Api.path(path) |> File.read!() |> Jason.decode!()
  end

  defp build_vars(vapid_config, prefix) do
    [
      {"VAPID_PUBKEY", vapid_config["publicKey"]},
      {"VAPID_PRIVKEY", vapid_config["privateKey"]},
      {"VAPID_SUBJECT", vapid_config["subject"]},
      {"VAPID_PREFIX", prefix}
    ]
  end
end
