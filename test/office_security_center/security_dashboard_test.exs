defmodule OfficeSecurityCenter.SecurityDashboardTest do
  use ExUnit.Case, async: true

  alias OfficeSecurityCenter.SecurityDashboard

  test "current_snapshot exposes the fixed outside-inside dashboard data" do
    snapshot = SecurityDashboard.current_snapshot()

    assert snapshot.page_title == "Office Sense"
    assert snapshot.title == "회사 보안 현황: 안과 밖"
    assert length(snapshot.outside.signals) == 3
    assert length(snapshot.inside.signals) == 4
    assert snapshot.cross_wall.count == 1
    assert snapshot.footer =~ "보안 운영 데이터 기준일: 2026-07-09"

    external_reputation = hd(snapshot.outside.signals)
    assert external_reputation.name == "외부 평판"
    assert external_reputation.grid_class == "gc1 gr2 reputation-combined"
    assert Enum.map(external_reputation.ministats, & &1.label) == ["뉴스", "채용"]
  end

  test "action_notice returns service-like feedback for dashboard actions" do
    assert SecurityDashboard.action_notice("lock_offboarded_account") ==
             "퇴사자 계정 잠금 요청을 접수했습니다."

    assert SecurityDashboard.action_notice("unknown_action") == "요청을 접수했습니다."
  end
end
