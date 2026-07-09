defmodule OfficeSecurityCenterWeb.WallLive do
  use OfficeSecurityCenterWeb, :live_view

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, page_title: "한눈보안")}
  end
end
