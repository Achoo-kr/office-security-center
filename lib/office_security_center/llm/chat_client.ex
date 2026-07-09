defmodule OfficeSecurityCenter.LLM.ChatClient do
  @moduledoc """
  Small OpenAI-compatible chat completions client.

  This is intentionally UI-agnostic so a future LiveView chat can call this
  context module without knowing HTTP request details.
  """

  @default_base_url "https://jiran-llm.algorix.services/v1"
  @default_model "claude-sonnet-5"
  @default_max_tokens 512
  @default_temperature 0.2
  @default_timeout 60_000

  defmodule Error do
    defexception [:reason, :status, :body, message: "LLM chat request failed"]
  end

  @type message :: %{required(:role) => String.t(), required(:content) => String.t()}
  @type completion_result :: {:ok, String.t()} | {:error, Error.t()}

  @spec complete(String.t(), keyword()) :: completion_result()
  def complete(prompt, opts \\ []) when is_binary(prompt) do
    chat_completion([%{role: "user", content: prompt}], opts)
  end

  @spec complete!(String.t(), keyword()) :: String.t()
  def complete!(prompt, opts \\ []) do
    case complete(prompt, opts) do
      {:ok, content} -> content
      {:error, error} -> raise error
    end
  end

  @spec chat_completion([message()], keyword()) :: completion_result()
  def chat_completion(messages, opts \\ []) when is_list(messages) do
    config = Keyword.merge(Application.get_env(:office_security_center, :openai, []), opts)

    with {:ok, api_key} <- fetch_api_key(config),
         {:ok, response} <- post_completion(messages, api_key, config) do
      parse_response(response)
    end
  end

  defp fetch_api_key(config) do
    case config |> Keyword.get(:api_key) |> normalize_string() do
      nil ->
        {:error,
         %Error{
           reason: :missing_api_key,
           message: "OPENAI_API_KEY is missing. Set it in .env or the shell environment."
         }}

      api_key ->
        {:ok, api_key}
    end
  end

  defp post_completion(messages, api_key, config) do
    request = [
      url: completions_url(Keyword.get(config, :base_url)),
      headers: [
        {"authorization", "Bearer #{api_key}"},
        {"content-type", "application/json"}
      ],
      json: %{
        model: Keyword.get(config, :model, @default_model),
        messages: messages,
        max_tokens: Keyword.get(config, :max_tokens, @default_max_tokens),
        temperature: Keyword.get(config, :temperature, @default_temperature)
      },
      receive_timeout: Keyword.get(config, :receive_timeout, @default_timeout)
    ]

    request_fun = Keyword.get(config, :request_fun, &Req.post/1)

    case request_fun.(request) do
      {:ok, response} ->
        {:ok, response}

      {:error, reason} ->
        {:error,
         %Error{reason: :request_failed, body: reason, message: request_error_message(reason)}}
    end
  end

  defp parse_response(%{status: status, body: body}) when status in 200..299 do
    case completion_content(body) do
      content when is_binary(content) ->
        {:ok, String.trim(content)}

      _unknown ->
        {:error,
         %Error{
           reason: :invalid_response,
           status: status,
           body: body,
           message: "LLM response did not include choices[0].message.content"
         }}
    end
  end

  defp parse_response(%{status: status, body: body}) do
    {:error,
     %Error{
       reason: :http_error,
       status: status,
       body: body,
       message: "LLM request failed with HTTP #{status}"
     }}
  end

  defp completion_content(%{"choices" => [%{"message" => %{"content" => content}} | _]}),
    do: content

  defp completion_content(%{choices: [%{message: %{content: content}} | _]}), do: content
  defp completion_content(_body), do: nil

  defp completions_url(nil), do: completions_url(@default_base_url)

  defp completions_url(base_url) do
    base_url
    |> String.trim()
    |> String.trim_trailing("/")
    |> Kernel.<>("/chat/completions")
  end

  defp normalize_string(value) when is_binary(value) do
    value = String.trim(value)
    if value == "", do: nil, else: value
  end

  defp normalize_string(_value), do: nil

  defp request_error_message(%{reason: reason}), do: "LLM request failed: #{inspect(reason)}"
  defp request_error_message(reason), do: "LLM request failed: #{inspect(reason)}"
end
