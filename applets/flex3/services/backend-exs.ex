defmodule Flex.BackendExs do
  use Flex.Service
  use Terminal

  defp specs(),
    do: %{
      route: %{initial: nil, check: :binary},
      name: %{initial: nil, check: :binary?},
      args: %{initial: [], check: {:list, nil, :binary}},
      env: %{initial: [], check: {:list, nil, {:tuple, 2, :binary}}}
    }

  defp setup(%{route: route, name: name, args: args, env: env}) do
    sid = Process.get(:__sid__)
    Log.debug("#{sid} starting")
    name = name || Path.basename(route, ".exs")
    {"", 0} = System.cmd("epmd", ["-daemon", "-address", "127.0.0.1"])

    # neither name nor sname set in nerves
    init_args = :init.get_arguments()
    [sname] = Keyword.get(init_args, :sname, [~c"terminal@localhost"])
    sname = sname |> to_string() |> String.to_atom()

    case Node.start(sname) do
      {:error, {:already_started, _}} -> :ok
      {:ok, _} -> :ok
      unexpected -> throw(unexpected)
    end

    # node start changes the :nocookie default
    cookie = Node.get_cookie() |> to_string()

    env = [
      {"BACKEND_NAME", name},
      {"BACKEND_COOKIE", cookie},
      {"BACKEND_ROUTE", route},
      {"BACKEND_ENTRY", Api.entry()},
      {"BACKEND_NODE", Node.self() |> to_string()},
      {"BACKEND_TMP", Terminal.tmp()},
      {"BACKEND_ROOT", Terminal.root()},
      {"BACKEND_HOME", Terminal.home()},
      {"BACKEND_DEV", inspect(Terminal.dev?())},
      {"BACKEND_DEVICE", inspect(Terminal.device?())},
      {"BACKEND_APPLETS", Api.path()}
      | env
    ]

    args =
      [
        "-pa",
        Flex.build(),
        "--cookie",
        cookie,
        "--sname",
        "#{name}@localhost",
        Api.path(route)
        | args
      ]

    wait(name, :pang)
    into = IO.binstream(self(), :line)
    opts = [into: into, stderr_to_stdout: true, env: env, cd: Terminal.home()]
    task = Api.async(fn -> MuonTrap.cmd("elixir", args, opts) end)
    # normal exit does not kill a linked task, so the node would stay in epmd
    clean(fn -> Api.kill(task) end)
    wait(name, :pong)
    loop("#{name}.exs")
  end

  defp loop(label) do
    receive do
      {:io_request, from, reply_as, {:put_chars, encoding, line}} ->
        send(from, {:io_reply, reply_as, :ok})
        line = :unicode.characters_to_binary(line, encoding, :utf8)
        line = line |> Api.printable() |> String.trim()
        Log.trace("#{label} #{encoding} #{line}")
        loop(label)

      {:io_request, from, reply_as, request} ->
        send(from, {:io_reply, reply_as, {:error, :request}})
        Log.warn(unexpected: request)
        loop(label)

      unexpected ->
        Log.warn(unexpected: unexpected)
        loop(label)
    end
  end

  # nerves fw node wont auto connect
  # fake ping to leave connection optional
  defp wait(name, res) do
    name = name |> to_charlist()

    fun = fn ->
      {:ok, names} = :net_adm.names(~c"localhost")
      names = Enum.into(names, %{})

      res ==
        case Map.has_key?(names, name) do
          false -> :pang
          true -> :pong
        end
    end

    Api.await(fun)
  end
end
