defmodule OfficeSecurityCenter.SecurityDashboardTest do
  use ExUnit.Case, async: true

  alias OfficeSecurityCenter.SecurityDashboard

  test "current_snapshot exposes the fixed outside-inside dashboard data" do
    snapshot = SecurityDashboard.current_snapshot()

    assert snapshot.page_title == "Office Sense"
    assert snapshot.title == "회사 보안 현황: 안과 밖"
    assert length(snapshot.outside.signals) == 4
    assert length(snapshot.inside.signals) == 4
    assert snapshot.cross_wall.count == 1
    assert snapshot.footer =~ "보안 운영 데이터 기준일: 2026-07-09"
  end
end
