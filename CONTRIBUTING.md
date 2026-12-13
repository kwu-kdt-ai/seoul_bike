# 기여 가이드 (CONTRIBUTING)

`seoul_bike` 팀 프로젝트(5명)에서 브랜치·커밋·PR을 다루는 규칙입니다.
처음 작업을 시작하기 전에 한 번 읽어 주세요.

---

## 1. 브랜치 구조

```
master   ── 배포 브랜치 (Oracle VM 자동 배포)
  ↑ PR (릴리스)
develop  ── 개발 통합 브랜치 (GitHub 기본 브랜치)
  ↑ PR
feature/* · fix/* · docs/* · refactor/*   ── 개인 작업 브랜치
```

| 브랜치 | 용도 | 어디서 만들기 | 어디로 PR |
|---|---|---|---|
| `master` | 실제 서비스 배포본. **병합되면 Oracle VM에 바로 배포됨** | — | — |
| `develop` | 기능을 모아 통합·테스트하는 곳 | — | `master` (릴리스할 때) |
| `feature/<기능>` | 새 기능 개발 | `develop` | `develop` |
| `fix/<버그>` | 버그 수정 | `develop` | `develop` |
| `docs/<문서>` | README 등 문서만 수정 | `develop` | `develop` |
| `refactor/<대상>` | 동작 변화 없는 코드 정리 | `develop` | `develop` |
| `hotfix/<버그>` | 배포 중 긴급 버그 수정 | `master` | `master` → 이후 `develop`에도 반영 |

### 규칙
- `master`, `develop`에는 **직접 push하지 않습니다.** 모든 변경은 PR로 들어갑니다.
- 브랜치 이름은 **영어 소문자 + 하이픈(`-`)** 으로 짓습니다.
  - 좋은 예: `feature/driver-route-map`, `fix/login-redirect`, `docs/readme-mlops`
  - 나쁜 예: `feature/기사페이지`, `Feature/Driver`, `test1`
- 한 브랜치에는 **한 가지 작업**만 담습니다. 작업이 끝나 병합되면 브랜치는 삭제합니다.

---

## 2. 작업 순서

```bash
# 1) 최신 develop 받기
git checkout develop
git pull origin develop

# 2) 작업 브랜치 만들기
git checkout -b feature/driver-route-map

# 3) 작업 후 커밋 (아래 커밋 규칙 참고)
git add .
git commit -m "feat: 기사 페이지에 수거 경로 지도 추가"

# 4) 원격에 올리기
git push -u origin feature/driver-route-map

# 5) GitHub에서 develop 대상으로 Pull Request 생성
```

작업 중에 `develop`이 많이 바뀌었다면 PR 올리기 전에 최신 내용을 반영해 주세요.

```bash
git checkout develop && git pull origin develop
git checkout feature/driver-route-map
git merge develop        # 충돌이 나면 해결 후 커밋
```

---

## 3. 커밋 메시지 규칙

```
<타입>: <무엇을 했는지 한 줄 요약>

(선택) 왜 바꿨는지, 자세한 설명
```

| 타입 | 언제 |
|---|---|
| `feat` | 새 기능 추가 |
| `fix` | 버그 수정 |
| `docs` | 문서 수정 (README 등) |
| `style` | 코드 의미 변화 없는 포맷·CSS 수정 |
| `refactor` | 기능 변화 없는 코드 구조 개선 |
| `test` | 테스트 추가·수정 |
| `chore` | 설정, 패키지(requirements), 배포 파일 등 |
| `data` | 데이터·모델 파일 추가·갱신 |

예시
```
feat: 관리자 대시보드에 구별 대여량 차트 추가
fix: 로그인 후 사용자 페이지로 이동하지 않던 문제 수정
docs: README MLOps 섹션 표 정리
chore: 배포용 requirements 분리
```

- 요약은 **한국어로, 50자 이내**, 마침표 없이 씁니다.
- `Update`, `수정`, `ㅇㅇ` 처럼 내용을 알 수 없는 메시지는 쓰지 않습니다.
- GitHub 웹에서 파일을 바로 고칠 때도 "Commit changes" 창의 메시지를 위 형식으로 바꿔 주세요.
- PR은 제목 앞에 타입을 쓰지 않고 **타입 라벨**로 구분합니다 (4장 참고).

---

## 4. Pull Request(PR) 규칙

1. **대상 브랜치(base)** 를 꼭 확인합니다. 일반 작업은 `develop`, 릴리스·hotfix만 `master`.
2. PR 제목에는 타입을 쓰지 않고 요약만 씁니다: `기사 페이지 수거 경로 지도 추가`
   - 대신 오른쪽 **Labels**에서 타입 라벨(`feat`, `fix`, `docs`, `style`, `refactor`, `test`, `chore`, `data`)을 **하나** 붙입니다.
   - 라벨이 없거나 둘 이상이면, 또는 제목 앞에 `feat:`처럼 타입을 쓰면 **PR 라벨 검사**(GitHub Actions)가 실패해 병합할 수 없습니다.
   - `develop` → `master` 릴리스 PR은 `v1.1 릴리스` 제목에 `chore` 라벨을 붙입니다.
3. PR 본문은 템플릿(자동으로 채워짐)에 맞춰 작성합니다.
4. 리뷰어를 **1명 이상** 지정하고, 승인(Approve)을 받은 뒤 병합합니다.
5. 병합 방식
   - `feature/*`, `fix/*` 등 → `develop`: **Squash and merge** (커밋 하나로 정리)
   - `develop` → `master`: **Create a merge commit**
6. 병합 후 작업 브랜치는 **Delete branch** 버튼으로 삭제합니다.
7. 충돌(conflict)이 나면 PR 작성자가 직접 해결합니다.

### 리뷰할 때
- 로컬에서 실행해 보거나 최소한 변경된 파일을 확인합니다.
- 의견은 구체적으로: "이 부분 이상해요" 대신 "`routers/driver.py` 42행에서 None일 때 에러 날 것 같아요".

---

## 5. 배포 (master)

- `master`에 병합되면 **GitHub Actions(`deploy-oracle.yml`)가 Oracle VM에 자동 배포**합니다. (약 3~4분, 배포 중 30초 정도 접속이 끊길 수 있음)
- 배포는 PM과 합의 후 `develop` → `master` PR로 진행합니다.
- 배포 후 사이트가 정상 동작하는지 확인하고, 문제가 있으면 `hotfix/*` 브랜치로 수정합니다.

---

## 6. 하면 안 되는 것

- `master`/`develop`에 직접 push, `git push --force`
- 비밀번호·API 키·`.env` 파일 커밋
- 수백 MB짜리 데이터·모델 파일을 그대로 커밋 (필요하면 팀과 먼저 상의)
- 다른 사람의 브랜치를 묻지 않고 수정·삭제
