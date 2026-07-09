defmodule OfficeSecurityCenterWeb.WallLive do
  use OfficeSecurityCenterWeb, :live_view

  import OfficeSecurityCenterWeb.DashboardComponents

  alias OfficeSecurityCenter.SecurityDashboard

  @impl true
  def mount(_params, _session, socket) do
    snapshot = SecurityDashboard.current_snapshot()

    {:ok, assign(socket, page_title: snapshot.page_title, snapshot: snapshot)}
  end
end
