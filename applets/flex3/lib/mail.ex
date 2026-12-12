defmodule Flex.Mail do
  use Terminal.Live

  def build(opts \\ []) do
    name = Keyword.get(opts, :name) || "mail"
    mpass = Keyword.get(opts, :mpass) || Api.path("secret/#{name}.pass")
    mconf = Keyword.get(opts, :mconf) || Api.path("secret/#{name}.exs")
    node = "#{name}@localhost" |> String.to_atom()
    env = [{"MAIL_PASS", File.read!(mpass)}, {"MAIL_CONF", mconf}]
    %{name: name, node: node, env: env}
  end

  def send(mail, node \\ :mail@localhost) do
    :rpc.call(node, Exports, :send, [mail])
  end
end
