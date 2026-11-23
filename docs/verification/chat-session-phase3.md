# Phase 3 채팅 안정성 및 Android 기능 이관

시작점 `b43fd8c`, 브랜치 `codex/ios-phase3-stability-parity`. 사용자가 실제 네트워크 안정성 검증 후 Android 화면 이관을 승인했다. Phase 2에서 남은 실제 HTTP 지연 취소를 루프백 테스트 서버로 재현한다. 백엔드 계약과 기존 데이터는 변경하지 않는다.

`testRealHTTPDelayedResponseCannotAlterNewSessionWhenConfigured`: 서버에서 최초 룸의 누락 조회 도착을 확인한 뒤 응답을 보류하고, 새 세션을 연결해 현재 메시지를 확인한다. 이후 보류된 응답을 해제하고 이전 복구 Task가 완료된 후 새 상태가 유지되는지 확인한다. 취소로 소켓에 응답이 실제 전달되었는지는 별도로 확인하지 못한다. `FANSTAGE_DERIVED_DATA=/tmp/FanStagePhase3SocketDerived scripts/test-phase1b-sockets.sh`: 종료 0, PASS 24 / FAIL 0 / SKIP 3 (기존 서버 2, HLS 1). 로그·결과 `/tmp/FanStagePhase1B.Wz0bO0/xcodebuild.log`, `/tmp/FanStagePhase1B.Wz0bO0/SocketTests.xcresult`; Xcode 26.6, iPhone 17 Pro 시뮬레이터 iOS 26.5.

장시간 자원 관찰과 화면 이관 전체 검증은 진행 중이다. 수행하지 않은 항목은 완료로 표기하지 않는다.

Android 데이터와 화면 계약을 대조해 아티스트 커뮤니티의 게시물·공지 탭과 대화별 읽지 않음 표시를 추가했다. 읽음 상태는 기존 가상 데이터처럼 메모리에 보관한다. `testConversationReadStateIsScopedPerArtist` 및 기존 전체 단위 테스트: PASS 21 / FAIL 0 / SKIP 7, `/tmp/FanStagePhase3Unit.log`, `/tmp/FanStagePhase3Unit.xcresult`. `testTabsCommunityAndMessageFlow`는 공지 선택과 대화 진입 전후 읽지 않음 상태를 확인: PASS 1, `/tmp/FanStagePhase3UI.log`, `/tmp/FanStagePhase3UI.xcresult`. 두 실행은 소켓 fixture 없이 수행했다.
