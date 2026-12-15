defmodule Flex.Identity do
  use Terminal.Live

  # Register, then authorize with the client_id the server returned.
  # The browser leaves this page and comes back to the same login URL.
  # `to` stays on that URL. `state` brings back the verifier and that client_id.
  @issuer "https://identity.yeico.com"
  @client_name "Yeico Flex"

  def issuer, do: @issuer
  def client_name, do: @client_name

  def base(uri) when is_binary(uri) do
    case URI.parse(uri) do
      %URI{scheme: scheme, host: host, port: port} when scheme in ["http", "https"] and is_binary(host) ->
        if port in [nil, 80, 443], do: "#{scheme}://#{host}", else: "#{scheme}://#{host}:#{port}"

      _ ->
        nil
    end
  end

  def base(_), do: nil

  # The login, absolute, with the caller in `to`. Identity sends the browser back here.
  def redirect_uri(base, path, dest) when is_binary(base) and is_binary(path) do
    base <> path <> "?" <> URI.encode_query(%{"to" => Base.encode16(dest || "/")})
  end

  def start(socket, %{base: base, path: path, referer: dest, identity_issuer: issuer, identity_name: client_name})
      when is_binary(base) do
    redirect_uri = redirect_uri(base, path, dest)
    verifier = url64(:crypto.strong_rand_bytes(32))
    challenge = :crypto.hash(:sha256, verifier) |> url64()

    with {:ok, meta} <- discovery(issuer),
         {:ok, client_id} <- register_client(meta, redirect_uri, client_name),
         endpoint when is_binary(endpoint) <- meta["authorization_endpoint"] do
      query =
        URI.encode_query(%{
          "client_id" => client_id,
          "client_name" => client_name,
          "redirect_uri" => redirect_uri,
          "response_type" => "code",
          "scope" => "openid email",
          "state" => verifier <> "." <> client_id,
          "code_challenge" => challenge,
          "code_challenge_method" => "S256"
        })

      {:ok, redirect(socket, external: endpoint <> "?" <> query)}
    else
      :register -> {:error, "Could not register this client."}
      _ -> {:error, "Could not reach #{issuer}."}
    end
  end

  def start(_socket, _state), do: {:error, "Could not build the link."}

  # `state` is the verifier, a dot, and the client_id from registration.
  def parts(state) when is_binary(state) do
    case String.split(state, ".", parts: 2) do
      [verifier, client_id] when verifier != "" and client_id != "" -> {verifier, client_id}
      _ -> nil
    end
  end

  def parts(_), do: nil

  def finish(code, verifier, redirect_uri, issuer, client_id, dest) do
    with true <- is_binary(verifier) and verifier != "",
         {:ok, meta} <- discovery(issuer),
         {:ok, token} <- token(meta, code, verifier, client_id, redirect_uri),
         {:ok, %{"email" => email, "sub" => sub}} <- userinfo(meta, token),
         true <- is_binary(email) and is_binary(sub) do
      {:ok, session_url(dest, email, sub)}
    else
      _ -> {:error, "Could not complete sign in."}
    end
  end

  defp session_url(dest, email, sub) do
    expiry = NaiveDateTime.shift(NaiveDateTime.utc_now(), second: 5)

    token =
      Terminal.encode(%{
        key: "guser",
        value: %{email: email, sub: sub},
        expiry: expiry,
        redirect: dest
      })

    "/put?" <> URI.encode_query(%{token: token})
  end

  defp register_client(%{"registration_endpoint" => endpoint}, redirect_uri, client_name) when is_binary(endpoint) do
    case Req.post(endpoint,
           json: %{
             "client_name" => client_name,
             "redirect_uris" => [redirect_uri],
             "grant_types" => ["authorization_code"],
             "response_types" => ["code"],
             "token_endpoint_auth_method" => "none",
             "scope" => "openid email"
           }
         ) do
      {:ok, %{status: 201, body: %{"client_id" => id}}} when is_binary(id) and id != "" -> {:ok, id}
      _ -> :register
    end
  end

  defp register_client(_meta, _redirect_uri, _client_name), do: :register

  defp discovery(issuer) do
    case Req.get(issuer <> "/.well-known/openid-configuration") do
      {:ok, %{status: 200, body: body}} when is_map(body) -> {:ok, body}
      _ -> :error
    end
  end

  defp token(%{"token_endpoint" => endpoint}, code, verifier, client_id, redirect_uri) when is_binary(endpoint) do
    case Req.post(endpoint,
           form: %{
             "grant_type" => "authorization_code",
             "code" => code,
             "redirect_uri" => redirect_uri,
             "client_id" => client_id,
             "code_verifier" => verifier
           }
         ) do
      {:ok, %{status: 200, body: body}} when is_map(body) -> {:ok, body}
      _ -> :error
    end
  end

  defp token(_meta, _code, _verifier, _client_id, _redirect_uri), do: :error

  defp userinfo(%{"userinfo_endpoint" => endpoint}, %{"access_token" => access}) when is_binary(endpoint) and is_binary(access) do
    case Req.get(endpoint, headers: [{"authorization", "Bearer " <> access}]) do
      {:ok, %{status: 200, body: body}} when is_map(body) -> {:ok, body}
      _ -> :error
    end
  end

  defp userinfo(_meta, _token), do: :error

  defp url64(bin), do: Base.url_encode64(bin, padding: false)
end
