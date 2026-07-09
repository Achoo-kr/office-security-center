defmodule OfficeSecurityCenter.SecurityDashboard do
  @moduledoc """
  Read model for the Office Sense executive security dashboard.

  The current implementation serves a fixed snapshot, but keeping that snapshot
  behind a context gives the LiveView the same shape it will have when this data
  starts coming from connectors, databases, or policy engines.
  """

  def current_snapshot do
    %{
      page_title: "Office Sense",
      brand: %{name: "Office Sense", subtitle: "CEO 보안 대시보드"},
      as_of: "2026-07-09 (목)",
      title: "회사 보안 현황: 안과 밖",
      subtitle: "왼쪽은 세상이 우리를 보는 눈, 오른쪽은 우리가 지키는 것. 가운데가 회사의 벽입니다",
      chips: [
        %{kind: "danger", text: "긴급 2"},
        %{kind: "warn", text: "확인 4"}
      ],
      outside: %{
        title: "밖에서 본 회사",
        subtitle: "세상이 우리를 보는 눈",
        heading_class: "gc1 gr1",
        signals: outside_signals()
      },
      inside: %{
        title: "안에서 지키는 회사",
        subtitle: "우리가 지키고 있는 것",
        heading_class: "gc3 gr1",
        signals: inside_signals()
      },
      wall_segments: wall_segments(),
      cross_wall: cross_wall_signal(),
      footer:
        "보안 운영 데이터 기준일: 2026-07-09. 개인 계정 정보는 기본 마스킹 처리되며, 실명과 원본 로그는 보안담당자 권한에서만 열람할 수 있습니다."
    }
  end

  def action_notice("open_dark_web_detail") do
    "상세 열람 요청을 보안담당자에게 전달했습니다."
  end

  def action_notice("schedule_certificate_renewal") do
    "인증서 갱신 일정을 담당자에게 요청했습니다."
  end

  def action_notice("request_person_investigation") do
    "요주의 인원 조사를 보안담당자에게 요청했습니다."
  end

  def action_notice("lock_offboarded_account") do
    "퇴사자 계정 잠금 요청을 접수했습니다."
  end

  def action_notice("request_officekeeper_quote") do
    "OfficeKeeper 설치 견적 요청을 접수했습니다."
  end

  def action_notice(_unknown_action) do
    "요청을 접수했습니다."
  end

  defp outside_signals do
    [
      %{
        id: :news_reputation,
        grid_class: "gc1 gr2",
        dot: "ok",
        name: "뉴스 평판",
        chip: %{kind: "ok", text: "정상"},
        value_fragments: [text("긍정 3 "), text("/", "sep"), text(" 부정 0")],
        details: [
          detail("Perplexity 특이사항 판정: 없음 / 7일 연속 특이 없음")
        ]
      },
      %{
        id: :hiring_reputation,
        grid_class: "gc1 gr3",
        dot: "ok",
        name: "채용 평판",
        chip: %{kind: "warn", text: "관찰"},
        value_class: "mono",
        value_fragments: [text("3.8")],
        details: [
          detail("Jobplanet, 30일 -0.2 / 최근 리뷰 키워드: 야근, 복지")
        ]
      },
      %{
        id: :dark_web_exposure,
        grid_class: "gc1 gr4",
        hot: true,
        dot: "danger",
        name: "다크웹 노출",
        chip: %{kind: "danger", text: "긴급"},
        link_no: 1,
        value_fragments: [text("신규 2건")],
        details: [
          detail("유형: 계정 정보 / 그중 1건은 퇴사자 계정으로 확인 / 상세 내용은 잠겨 있습니다")
        ],
        actions: [
          %{
            id: :open_dark_web_detail,
            label: "상세 열람: ZeroDarkWeb Pro 🔒",
            style: [:lock, :small]
          }
        ]
      },
      %{
        id: :homepage_gateway,
        grid_class: "gc1 gr5",
        dot: "warn",
        name: "홈페이지 관문",
        chip: %{kind: "warn", text: "확인"},
        value_fragments: [text("가동 중")],
        details: [
          detail([text("보안 인증서 만료 "), text("D-14", "mono")])
        ],
        actions: [
          %{id: :schedule_certificate_renewal, label: "갱신 일정 잡기", style: :small}
        ]
      }
    ]
  end

  defp inside_signals do
    [
      %{
        id: :mail_flow,
        grid_class: "gc3 gr2",
        dot: "warn",
        name: "메일 흐름 (SpamSniper)",
        chip: %{kind: "warn", text: "비정상 5건"},
        value_class: "mono",
        value_fragments: [text("1,240통")],
        bandbar?: true,
        sparkline_points:
          "0,18 20,17 40,19 60,15 80,16 100,13 120,15 140,12 160,14 180,11 200,13 220,10 240,12",
        details: [
          detail("평소 범위 1,000~1,400 (같은 요일 4주 기준)"),
          detail("지난 1년 송수신 추이 / 주요 상대: LG전자, KISA, 삼성전자"),
          %{
            fragments: [text("새 상대 3곳: fifan.com, directusa.com, 대한상공회의소(korcham.net)")],
            tag: %{kind: "warn", text: "확인 필요"}
          }
        ]
      },
      %{
        id: :watched_person,
        grid_class: "gc3 gr3",
        hot: true,
        dot: "danger",
        name: "요주의 인원",
        chip: %{kind: "danger", text: "긴급 1건"},
        chain: [
          %{class: "cnt hot", label: "휴일 메일", small: "7/3"},
          %{class: "int hot", label: "USB 시도 12건", small: "7/7 19:00"},
          %{class: "cnt hot", label: "외부 첨부 메일", small: "19:05"}
        ],
        details: [
          detail("같은 인원의 메일, PC 이벤트 12건 누적 / 실명은 보안담당자 권한에서만 표시됩니다")
        ],
        actions: [
          %{id: :request_person_investigation, label: "보안담당자 조사 지시", style: [:primary, :small]}
        ]
      },
      %{
        id: :offboarded_account,
        grid_class: "gc3 gr4",
        hot: true,
        dot: "danger",
        name: "퇴사자 계정 활동",
        chip: %{kind: "danger", text: "긴급"},
        link_no: 1,
        value_fragments: [text("메일 5건 발송")],
        details: [
          detail([
            text("퇴사자 계정 "),
            text("w***@jiran.com", "mono"),
            text(" 에서 지난 24시간 발송 / 다크웹 노출 계정과 동일")
          ])
        ],
        actions: [
          %{id: :lock_offboarded_account, label: "계정 잠금 지시", style: [:primary, :small]}
        ]
      },
      %{
        id: :pc_defense,
        grid_class: "gc3 gr5",
        dot: "warn",
        name: "내부 PC 방어 (OfficeKeeper)",
        chip: %{kind: "warn", text: "확인"},
        ministats: [
          %{label: "백신", value: "90/90"},
          %{label: "DLP", value: "81/90", value_class: "warn-t"},
          %{label: "기기", value: "100대"}
        ],
        details: [
          %{
            fragments: [text("영업2팀 USB +50% (10 -> 15건)")],
            tag: %{kind: "warn", text: "확인"}
          },
          %{
            fragments: [text("연구개발부 파일 반출 +20%: 배포 일정 일치")],
            tag: %{kind: "ok", text: "정상 추정"}
          }
        ],
        prescription: %{
          text: "처방: 미설치 9명에 OfficeKeeper 설치",
          action: %{id: :request_officekeeper_quote, label: "설치 견적", style: :small}
        }
      }
    ]
  end

  defp wall_segments do
    [
      %{class: "gc2 gr2 first"},
      %{class: "gc2 gr3"},
      %{class: "gc2 gr4", crack?: true, link_no: 1},
      %{class: "gc2 gr5 last"}
    ]
  end

  defp cross_wall_signal do
    %{
      count: 1,
      link_no: 1,
      title: "다크웹 노출 계정 = 퇴사자 계정, 지난 24시간 메일 5건 발송",
      description: "밖의 노출과 안의 발신 활동이 같은 계정에서 관측되었습니다. 계정 잠금과 비밀번호 변경을 권고합니다.",
      action: %{id: :lock_offboarded_account, label: "계정 잠금 지시", style: :primary},
      empty: "그 외 이번 주 벽을 관통한 신호는 없습니다"
    }
  end

  defp detail(text) when is_binary(text), do: %{fragments: [text(text)]}
  defp detail(fragments) when is_list(fragments), do: %{fragments: fragments}

  defp text(text), do: %{text: text}
  defp text(text, class), do: %{text: text, class: class}
end
