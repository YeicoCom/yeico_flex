defmodule Flex.SerialExport do
  use Flex.Service
  use Terminal

  defp specs(),
    do: %{
      tty: %{initial: nil, check: :binary},
      bits: %{initial: "8n1", check: {:in, ["8n1"]}},
      port: %{initial: 0, check: {:integer, 0, 65_535}},
      bauds: %{initial: 9600, check: {:in, [9600, 57600, 115_200]}},
      ip: %{initial: "127.0.0.1", check: {:in, ["127.0.0.1", "0.0.0.0"]}}
    }

  defp setup(config) do
    sid = Process.get(:__sid__)
    Api.debug("#{sid} run")

    try do
      config = check_tty(config)
      {cmd, args} = socat(config)
      into = IO.binstream(self(), :line)
      # the listening notice is written to stderr
      opts = [into: into, stderr_to_stdout: true]
      task = Api.async(fn -> MuonTrap.cmd(cmd, args, opts) end)
      clean(fn -> Api.kill(task) end)
      loop(sid)
    rescue
      e in RuntimeError -> Log.warn("#{sid} #{e.message}")
    end
  end

  defp loop(sid) do
    receive do
      {:io_request, from, reply_as, {:put_chars, encoding, line}} ->
        send(from, {:io_reply, reply_as, :ok})
        line = :unicode.characters_to_binary(line, encoding, :utf8)
        line = line |> Api.printable() |> String.trim()
        # Log.trace("#{sid} #{line}")
        # 2026/12/10 19:57:44 socat[32567] N listening on LEN=16 AF=2 127.0.0.1:4041
        if String.contains?(line, "listening on"), do: ready()
        loop(sid)

      # task exit and any other message restart the export
      unexpected ->
        Log.warn(unexpected: unexpected)
    end
  end

  defp socat(%{tty: tty, bauds: bauds, ip: ip, port: port}) do
    link = "TCP-LISTEN:#{port},bind=#{ip},reuseaddr"

    tty =
      case :os.type() do
        {:unix, :linux} ->
          "#{tty},b#{bauds},raw,echo=0"

        {:unix, :darwin} ->
          "#{tty},ispeed=#{bauds},ospeed=#{bauds},clocal=1,nonblock=1,raw,echo=0"
      end

    args = ["-d", "-d", link, tty]

    # sudo creates two processes; muontrap kills the group
    case Terminal.user() do
      "root" -> {"socat", args}
      _ -> {"sudo", ["socat" | args]}
    end
  end

  defp check_tty(config = %{tty: tty}) do
    # otherwise tty device gets created by socat under sudo
    case File.lstat(tty) do
      {:ok, %File.Stat{type: :device}} ->
        config

      # serial/by-id links are relative
      {:ok, %File.Stat{type: :symlink}} ->
        with {:ok, path} <- File.read_link(tty),
             dir <- Path.dirname(tty),
             path <- Path.expand(path, dir),
             {:ok, %File.Stat{type: :device}} <- File.lstat(path) do
          config
        else
          result ->
            onerror(result)
        end

      # socat wont open tty until connection
      # socat creates regular file if tty if not found
      # tty may be removed while waiting for connection
      # risky because of the long reconnection delay
      # socat exits on socket disconnection allowing removed tty detection
      result = {:ok, %File.Stat{type: :regular}} ->
        cmd = prepend_sudo("rm -f #{tty}")
        System.shell(cmd, stderr_to_stdout: true)
        onerror(result)

      result ->
        onerror(result)
    end
  end

  defp prepend_sudo(cmdline) do
    # sudo creates two processes
    case Terminal.user() do
      "root" -> cmdline
      _ -> "sudo #{cmdline}"
    end
  end

  defp onerror({:error, error}), do: raise(inspect(error))
  defp onerror(result), do: raise(inspect(result))
end
