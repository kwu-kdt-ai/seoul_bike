# 서울 바이크 앱 (Flutter)

> 사용자 앱과 기사 앱, 두 앱이 함께 쓰는 공통 패키지 / Dart pub workspace 하나로 묶음 (이슈 #40)

## 구조

| 폴더 | 패키지 | 안드로이드 패키지 이름 | 내용 |
| --- | --- | --- | --- |
| `packages/core` | `seoulbike_core` | 해당 없음 | 디자인 토큰, 테마, API 클라이언트, 토큰 저장, 공통 컴포넌트, 시작과 로그인 화면 |
| `user_app` | `seoulbike_user` | `com.kwukdt.seoulbike` | 사용자 앱 |
| `driver_app` | `seoulbike_driver` | `com.kwukdt.seoulbike.driver` | 기사 앱 |

- 안드로이드 패키지 이름은 카카오 키 해시, 구글 OAuth 클라이언트 등록에 쓰이므로 바꾸지 않기
- 화면은 디자인 가이드 7장 값(`SbColors`, `SbText`, `SbSpace`, `SbRadius`, `SbIcons`, `SbImages`)과 공통 컴포넌트만 사용

## 처음 실행

```bash
cd app
flutter pub get                 # 세 패키지를 한 번에 받음

cd user_app                     # 또는 driver_app
flutter run                     # 기본 서버: 배포 주소
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000   # 에뮬레이터에서 내 PC의 uvicorn
```

- Flutter 3.50 이상 (Material 위젯이 `material_ui` 패키지로 나뉜 버전)
- 검사: `app` 폴더에서 `flutter analyze`, 테스트는 폴더마다 따로 실행 (공통 패키지 그림이 각 폴더에서만 묶임)

```bash
for d in packages/core user_app driver_app; do (cd $d && flutter test); done
```

## 공통 패키지

- 디자인 토큰: 색표, Pretendard(400, 600, 700, `fonts/`에 포함, SIL OFL), 글자 크기 단계, 간격과 둥글기
- API 클라이언트
  - 저장된 접근 토큰을 자동으로 붙임
  - 401이면 재발급 토큰으로 `POST /auth/refresh`를 한 번 부르고 원래 요청을 다시 보냄
  - 재발급도 실패하면 토큰을 지우고 로그인 화면으로
- 토큰 저장: `flutter_secure_storage` (안드로이드 키스토어 암호화)
- 기능별 API (서버 응답과 같은 칸 이름의 Dart 모델로 돌려줌)
  - `AuthApi`: 로그인, 회원가입, 아이디 찾기, 비밀번호 찾기 (인증번호 요청과 확인)
  - `StationApi`: 지도 목록, 상세, 예상 재고, 가까운 대여소, 즐겨찾기, 대여와 반납
  - `ReportApi`: 고장 사진 올리기와 AI 판별, 신고 접수
  - `DriverApi`: 지시서 목록, 오늘 작업 요약, 최단 경로, 시작과 완료
- 공통 컴포넌트: 주 버튼, 보조 버튼, 위험 버튼, 카카오 버튼, 구글 버튼, 입력 칸, 비밀번호 조건 줄, 입력 화면 틀, 재고 상태 배지
- 앱 시작 흐름 `SbSessionGate`: 시작 화면에서 사진과 저장된 로그인 정보 확인 ⇒ 홈, 로그인 화면, 다른 역할 안내 화면 중 하나

## 1차 디자인 (#38, #86)

> 원본은 `design/1st-login` 브랜치 (develop에는 합치지 않음)

| 화면 | 사용자 앱 | 기사 앱 |
| --- | --- | --- |
| 시작 화면 | 맑은 사진, 로고, 문구, 실제로 불러온 만큼 차는 진행 막대 | 같음 |
| 로그인 | 카카오, 구글 ⇒ 아이디 로그인 ⇒ 아이디 찾기, 비밀번호 찾기, 회원가입 | 사번 로그인 ⇒ 카카오, 구글 ⇒ 연결 안내 |
| 회원가입, 찾기 | 서버 API 연결, 오류와 안내는 서버 문구 그대로 | 없음 |
| 앱 아이콘 | SEOUL / BIKE 두 줄 | SEOUL BIKE / DRIVER |

- 시작 화면에 할 일을 더하려면 `SbSessionGate`의 `tasks`에 넣기 (끝날 때마다 막대가 그만큼 참)
- 카카오, 구글 버튼은 콘솔 설정(#59) 전이라 누르면 준비 중 안내만 보여 줌
- 사진은 상태 표시줄 뒤까지 채움 (`main`에서 `sbUseEdgeToEdge()`)
- 알림 아이콘은 `@drawable/ic_stat_notify` (두 앱 같은 흰색 로고)
- 위젯 테스트는 앱에 `preloadImages: false`를 넘겨 시작 화면에서 사진을 읽지 않음
- 로그인 화면의 앱 버전은 각 앱 `main.dart`의 `appVersion` (pubspec.yaml의 version과 같게 올리기)

## 카카오 지도 패키지 후보

> pub.dev 정보 기준 (2026-12-27 확인) / 실제 기기에서 4개 자치구 대여소 핀을 모두 올려 보고 정하기

| 패키지 | 방식 | 최근 버전 | 고르면 달라지는 것 |
| --- | --- | --- | --- |
| [kakao_map_sdk](https://pub.dev/packages/kakao_map_sdk) | 카카오맵 네이티브 SDK | 1.3.2 (2026-12) | 핀이 많아도 부드럽게 움직일 가능성이 큼 / 카카오 콘솔에 네이티브 앱 키와 키 해시 등록 필요 |
| [kakao_map_plugin](https://pub.dev/packages/kakao_map_plugin) | 웹뷰 안의 카카오맵 JavaScript | 1.1.0 (2026-11) | 지금 웹 지도 코드와 같은 방식이라 옮기기 쉬움 / 핀이 많으면 느려질 수 있고, 웹 도메인 등록 방식 |
| [kakao_maps_flutter](https://pub.dev/packages/kakao_maps_flutter) | 카카오맵 SDK v2 (네이티브) | 0.2.2 (2026-08) | 네이티브 방식이지만 사용자가 적고 버전이 아직 0.x |

- 1순위 kakao_map_sdk, 기기에서 핀 성능이나 마커 처리가 부족하면 kakao_map_plugin으로

## 지도 시험 화면 (#76)

> kakao_map_sdk를 실제 폰에서 확인하는 임시 화면 / 두 앱 임시 홈의 **지도 시험** 버튼 / 실제 지도 화면(#60, #61)이 생기면 지우기

```bash
cd app/user_app                 # 또는 driver_app
flutter run --dart-define=KAKAO_NATIVE_APP_KEY=<네이티브 앱 키>
flutter build apk --release --dart-define=KAKAO_NATIVE_APP_KEY=<네이티브 앱 키>   # 릴리스 확인
```

- 실제 폰(ARM)에서만 지도가 뜸, PC 에뮬레이터(x86)는 지원하지 않음
- 네이티브 앱 키는 저장소에 넣지 않고 실행할 때 넘기기
- 화면에 보이는 것
  - 지도 준비 시간, 대여소 수와 핀 수, 핀을 올리는 데 걸린 시간
  - 키 해시 (복사 버튼, 카카오 콘솔 안드로이드 플랫폼에 등록)
  - 일반 핀과 LOD 핀 전환, 내 위치 버튼
  - 핀을 누르면 지금 대수와 1시간 뒤 예상 재고
- 인증 실패는 화면 위에 코드로 표시 (401이면 키 해시, 403이면 콘솔의 카카오맵 사용 설정 확인)
- 릴리스 빌드도 지금은 디버그 키로 서명하므로 키 해시가 같음 (배포용 서명 키를 만들면 그 해시도 등록)
- 위치 권한(정밀, 대략)은 두 앱 매니페스트에, 릴리스 축소 예외 규칙은 `android/app/proguard-rules.pro`에 있음
- 지도 위젯은 네이티브 앱 키가 있어야 화면에 떠서, 콘솔 설정과 함께 2주차 "지도와 이용 중" 작업에서 붙이기
