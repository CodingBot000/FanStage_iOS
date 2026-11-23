# Phase 3 채팅 안정성 및 Android 기능 이관

시작점 `b43fd8c`, 브랜치 `codex/ios-phase3-stability-parity`. 사용자가 실제 네트워크 안정성 검증 후 Android 화면 이관을 승인했다. Phase 2에서 남은 실제 HTTP 지연 취소를 루프백 테스트 서버로 재현한다. 백엔드 계약과 기존 데이터는 변경하지 않는다.

`testRealHTTPDelayedResponseCannotAlterNewSessionWhenConfigured`: 서버에서 최초 룸의 누락 조회 도착을 확인한 뒤 응답을 보류하고, 새 세션을 연결해 현재 메시지를 확인한다. 이후 보류된 응답을 해제하고 이전 복구 Task가 완료된 후 새 상태가 유지되는지 확인한다. 취소로 소켓에 응답이 실제 전달되었는지는 별도로 확인하지 못한다. `FANSTAGE_DERIVED_DATA=/tmp/FanStagePhase3SocketDerived scripts/test-phase1b-sockets.sh`: 종료 0, PASS 24 / FAIL 0 / SKIP 3 (기존 서버 2, HLS 1). 로그·결과 `/tmp/FanStagePhase1B.Wz0bO0/xcodebuild.log`, `/tmp/FanStagePhase1B.Wz0bO0/SocketTests.xcresult`; Xcode 26.6, iPhone 17 Pro 시뮬레이터 iOS 26.5.

장시간 자원 관찰과 화면 이관 전체 검증은 진행 중이다. 수행하지 않은 항목은 완료로 표기하지 않는다.

Android 데이터와 화면 계약을 대조해 아티스트 커뮤니티의 게시물·공지 탭과 대화별 읽지 않음 표시를 추가했다. 읽음 상태는 기존 가상 데이터처럼 메모리에 보관한다. `testConversationReadStateIsScopedPerArtist` 및 기존 전체 단위 테스트: PASS 21 / FAIL 0 / SKIP 7, `/tmp/FanStagePhase3Unit.log`, `/tmp/FanStagePhase3Unit.xcresult`. `testTabsCommunityAndMessageFlow`는 공지 선택과 대화 진입 전후 읽지 않음 상태를 확인: PASS 1, `/tmp/FanStagePhase3UI.log`, `/tmp/FanStagePhase3UI.xcresult`. 두 실행은 소켓 fixture 없이 수행했다.

추천 카드 추가 후 기존 UI 테스트가 동일한 `Studio session` 텍스트 두 개를 구분하지 못해 실패했다(`/tmp/FanStagePhase3VideoUI.log`, `/tmp/FanStagePhase3VideoUI.xcresult`). 기존 LIVE 카드 첫 항목을 명시적으로 선택하도록 테스트 쿼리를 조정해 재검증한다. 이 변경은 검증 조건을 삭제하지 않는다.

`testLocalSocketLifecycleObservationWhenConfigured`는 루프백 WebSocket 연결·중단을 120초간 227회 반복했다. 테스트 프로세스 상주 메모리 최초 304,283,648바이트·최종 258,703,360바이트·관측 최대 317,014,016바이트. `/tmp/FanStagePhase3Observe.WS6hIr/xcodebuild.log`, `/tmp/FanStagePhase3Observe.WS6hIr/Observation.xcresult`. 이는 단일 시뮬레이터의 짧은 관찰치이며 누수 부재 또는 장시간 안정성을 보증하지 않는다. 저장·삭제 정책이나 서버 한도는 바꾸지 않았다.

Discover 추천 카드와 합성 테스트 영상 경로, Debug의 로컬 서버 영상 7개를 추가했다. 로컬 영상은 Android와 같은 파일명과 서버 경로를 사용하며, 개인 MP4는 저장소에 포함하지 않는다. UI 테스트의 동일 제목 선택 모호성을 고친 뒤 `/tmp/FanStagePhase3VideoUI2.log`, `/tmp/FanStagePhase3VideoUI2.xcresult`에서 PASS 1을 확인했다. 이 실행 이후 합성 테스트 영상 카드가 추가되어 최종 재검증이 필요하다.

## 최종 회귀와 현재 상태

최종 실행 코드 기준 `824a202`; 그 뒤 문서 커밋은 코드를 변경하지 않는다. 환경 Xcode 26.6, iPhone 17 Pro 시뮬레이터 iOS 26.5.

| 명령 | 결과 | 로그·결과 |
|---|---|---|
| `FANSTAGE_DERIVED_DATA=/tmp/FanStagePhase3FinalDerived scripts/test-phase1b-sockets.sh` | 종료 0, PASS 25 / FAIL 0 / SKIP 4 | `/tmp/FanStagePhase3FinalSockets.log`, `/tmp/FanStagePhase1B.vNmMJB/SocketTests.xcresult`; 서버 2·HLS 1·관찰 1 미설정 |
| `FANSTAGE_DERIVED_DATA=/tmp/FanStagePhase3FinalDerived FANSTAGE_TEST_SELECTION='-only-testing:FanStageUITests' scripts/test-local-chat.sh` | 종료 0, PASS 3 / FAIL 0 / SKIP 0 | `/tmp/FanStagePhase3FinalUIXcode.log`, `/tmp/FanStagePhase3FinalDerived/Logs/Test/Test-FanStage-2026.11.23_19-29-24-+0900.xcresult` |
| `FANSTAGE_DERIVED_DATA=/tmp/FanStagePhase3FinalDerived scripts/test-local-chat.sh` | 종료 0, PASS 23 / FAIL 0 / SKIP 6 | `/tmp/FanStagePhase3FinalServerXcode.log`, `/tmp/FanStagePhase3FinalDerived/Logs/Test/Test-FanStage-2026.11.23_19-31-05-+0900.xcresult`; 소켓 fixture 4·HLS 1·관찰 1 미설정 |
| `xcodebuild ... -only-testing:FanStageTests test` | 종료 0, PASS 21 / FAIL 0 / SKIP 8 | `/tmp/FanStagePhase3FinalUnit.log`, `/tmp/FanStagePhase3FinalUnit.xcresult`; 서버 2·소켓 fixture 4·HLS 1·관찰 1 미설정 |
| `xcodebuild ... build`, `xcodebuild ... analyze` | 각각 종료 0, PASS | `/tmp/FanStagePhase3FinalBuild.log`, `/tmp/FanStagePhase3FinalAnalyze.log` |

UI 검증에서 기존 조건을 완화하지 않고 동일 제목 선택 모호성만 수정했다. HTTP 지연 테스트는 서버에서 실제 요청을 보류한 뒤 취소·해제를 관측했으나, 취소된 클라이언트가 이전 응답을 실제로 수신했다고 주장하지 않는다. 120초 관찰은 장시간 누수 검증의 대체가 아니다. Android의 로딩·오류·빈 상태, 아티스트 상세 디자인, 재생 상태 및 일부 현지화 등은 여전히 미완료다. [기능 대조](../android-parity.md)

**Phase 3: PARTIAL.** 테스트 DB 볼륨과 개인 미디어는 삭제하거나 저장소에 추가하지 않았다.

## 후속 진행 — 2026-11-23

사용자는 자원 관찰 범위로 기존 120초 실행을 유지하기로 결정했다. 이 관찰은 누수 부재나 더 긴 운영 시간의 안정성을 증명하지 않는다. 추가로 플레이어 대기 상태를 표시하고, 소스가 바뀐 뒤 이전 항목의 지연 오류가 새 항목에 반영되지 않도록 관찰자 소유권을 보완했다. 가상 콘텐츠의 한국어 표시와 커뮤니티 빈 상태를 추가했다.
