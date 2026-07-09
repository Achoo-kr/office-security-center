defmodule OfficeSecurityCenter.LLM.ChatClientTest do
  use ExUnit.Case, async: true

  alias OfficeSecurityCenter.LLM.ChatClient

  test "complete posts an OpenAI-compatible chat completion request" do
    parent = self()

    request_fun = fn request ->
      send(parent, {:request, request})

      {:ok,
       %Req.Response{
         status: 200,
         body: %{
           "choices" => [
             %{"message" => %{"content" => "  확인했습니다.  "}}
           ]
         }
       }}
    end

    assert {:ok, "확인했습니다."} =
             ChatClient.complete("요약해줘",
               api_key: "test-key",
               base_url: "https://jiran-llm.algorix.services/v1/",
               request_fun: request_fun
             )

    assert_receive {:request, request}

    assert request[:url] == "https://jiran-llm.algorix.services/v1/chat/completions"
    assert {"authorization", "Bearer test-key"} in request[:headers]
    assert request[:json].model == "claude-sonnet-5"
    assert request[:json].messages == [%{role: "user", content: "요약해줘"}]
    assert request[:json].max_tokens == 512
    assert request[:json].temperature == 0.2
    assert request[:receive_timeout] == 60_000
  end

  test "complete returns an error when OPENAI_API_KEY is missing" do
    assert {:error, error} = ChatClient.complete("안녕", api_key: nil)

    assert error.reason == :missing_api_key
    assert Exception.message(error) =~ "OPENAI_API_KEY is missing"
  end

  test "complete returns HTTP errors without raising" do
    request_fun = fn _request ->
      {:ok, %Req.Response{status: 401, body: %{"error" => "invalid key"}}}
    end

    assert {:error, error} =
             ChatClient.complete("안녕", api_key: "bad-key", request_fun: request_fun)

    assert error.reason == :http_error
    assert error.status == 401
  end
end
