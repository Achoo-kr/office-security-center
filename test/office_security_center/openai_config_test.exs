defmodule OfficeSecurityCenter.OpenAIConfigTest do
  use ExUnit.Case, async: true

  test "runtime config exposes OpenAI-compatible settings" do
    openai_config = Application.fetch_env!(:office_security_center, :openai)

    assert Keyword.has_key?(openai_config, :api_key)
    assert Keyword.has_key?(openai_config, :base_url)
    assert Keyword.has_key?(openai_config, :model)
  end
end
