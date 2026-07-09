defmodule OfficeSecurityCenterWeb.WallLiveTest do
  use OfficeSecurityCenterWeb.ConnCase

  import Phoenix.LiveViewTest

  test "GET / renders the fixed outside-inside dashboard", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/")

    assert html =~ "회사 보안 현황: 안과 밖"
    assert html =~ "Office Sense"
    assert html =~ ~s(/images/office-sense-mark.png)
    assert html =~ "보안 운영 데이터 기준일: 2026-07-09"
    refute html =~ "한눈" <> "보안"
    refute html =~ "프로토타입" <> " v0.2"
    refute html =~ "시연" <> " 데이터"
    refute html =~ "fixed-view-label"
    refute html =~ ~s(id="scenario")
    refute html =~ "안 2 아침 브리핑"
    refute html =~ "안 6 리스크 지도"
  end
end
