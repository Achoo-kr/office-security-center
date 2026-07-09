defmodule OfficeSecurityCenterWeb.WallLive do
  use OfficeSecurityCenterWeb, :live_view

  import OfficeSecurityCenterWeb.DashboardComponents

  alias OfficeSecurityCenter.SecurityDashboard

  @notice_ttl_ms 1_800

  @impl true
  def mount(_params, _session, socket) do
    snapshot = SecurityDashboard.current_snapshot()

    {:ok, assign(socket, page_title: snapshot.page_title, snapshot: snapshot, action_notice: nil)}
  end

  @impl true
  def handle_event("dashboard_action", %{"action" => action}, socket) do
    if connected?(socket) do
      Process.send_after(self(), :clear_action_notice, @notice_ttl_ms)
    end

    {:noreply, assign(socket, action_notice: SecurityDashboard.action_notice(action))}
  end

  @impl true
  def handle_info(:clear_action_notice, socket) do
    {:noreply, assign(socket, action_notice: nil)}
  end
end
