# 고장 사진 판별 모델 (이슈 #43)

> 고장 신고 사진 한 장으로 고장 종류를 추천하는 이미지 분류 모델 / 종류 목록은 `serving/fault_label.py`

## 고장 종류 (7종 + 기타)

| 코드 | 이름 | 예시 |
| --- | --- | --- |
| tire | 타이어 | 펑크, 바람 빠짐, 휠 휨 |
| chain | 체인 | 빠짐, 끊어짐, 녹 |
| brake | 브레이크 | 레버 헐거움, 선 끊어짐 |
| saddle | 안장 | 찢어짐, 높이 조절 안 됨 |
| pedal | 페달 | 빠짐, 부러짐 |
| lock | 잠금장치와 단말기 | QR 단말기 깨짐, 잠금 안 됨 |
| basket | 바구니와 핸들 | 바구니 찌그러짐, 핸들 휨 |
| other | 기타 | 위에 없는 고장 |

- "잘 모르겠어요"는 화면 선택지로만 두고 모델 종류에서는 빼기
- 판별 확률이 `AI_CONFIDENCE_MIN`(지금 0.6)보다 낮으면 추천 칩 없이 "AI가 판별하지 못했어요"

## 사진 폴더 구조

```
ml/fault/data/            ← 사진은 git에 올리지 않음 (.gitignore)
├── raw/                  ← 모은 사진 그대로, 종류별 폴더
│   ├── tire/
│   ├── chain/
│   ├── brake/
│   ├── saddle/
│   ├── pedal/
│   ├── lock/
│   ├── basket/
│   └── other/
├── public_src/           ← 내려받은 공개 데이터 원본 (DelftBikes, Roboflow)
├── public/               ← prepare_public.py가 만든 공개 사진 (종류별 폴더, 확인 뒤 Supabase train/에 올림)
├── split/                ← split.py가 만드는 학습용 폴더 (train, val, test 아래 같은 종류별 폴더)
└── labels.csv            ← 사진마다 출처와 사용 조건 기록
```

- 사진 원본은 Supabase Storage 비공개 버킷 `report-photos`의 `train/<고장 종류>/`에 보관하고, 학습할 때만 `ml/fault/data/raw/`로 내려받기
  - 앱 신고 사진은 서버가 `reports/연/월/`에 저장하므로 `train/`과 섞이지 않음
  - 무료 요금제 저장 공간이 1GB라 긴 변 1024px 정도로 줄여서 올리기 (모델 입력은 224px)
- `labels.csv` 칼럼: `file, label, source, license, taken_by, note`
  - `source`: `self`(직접 촬영), `public`(공개 이미지), `report`(서비스 신고 사진, 관리자가 고친 결과)
  - `license`: 공개 이미지만 사용 조건 적기 (상업적 이용 가능 여부와 상관없이 출처 표기 조건 확인)

## 수집 목표 (1차)

| 구분 | 종류당 장수 | 전체 |
| --- | --- | --- |
| 1차 학습 최소 | 120장 (학습 80, 검증 20, 시험 20) | 960장 |
| 1차 목표 | 200장 | 1,600장 |

- 브레이크처럼 겉으로 잘 안 보이는 고장은 레버, 선이 보이게 가까이 찍기
- 같은 자전거를 각도만 바꿔 여러 장 찍었으면 `split.py`가 같은 묶음으로 나누도록 파일 이름 앞에 묶음 번호 붙이기 (예: `b012_1.jpg`, `b012_2.jpg`)
  - 비슷한 사진이 학습과 시험에 함께 들어가면 정확도가 실제보다 높게 나옴

## 촬영 규칙

- 휴대전화 세로 사진, 고장 부위가 화면 가운데에 크게
- 밝은 낮, 흐린 날, 밤 조명을 섞어서
- 얼굴, 차 번호판, 다른 사람 소지품이 나오지 않게
- 정상 자전거 사진은 넣지 않기 (신고 화면에서는 이미 고장이라고 판단한 사진만 들어옴)

## 학습 순서

```bash
# 학습 전용 패키지 (서버 requirements에는 넣지 않음)
pip install -r ml/fault/requirements.txt

# 0) Supabase train/ 사진 내려받기 (서버와 같은 SUPABASE_S3_* 환경 변수 필요, 이미 받은 사진은 건너뜀)
python ml/fault/download_train.py --taken-by 장수연

# 1) 학습, 검증, 시험 나누기 (묶음 번호 기준, 8:1:1)
python ml/fault/split.py --raw ml/fault/data/raw --out ml/fault/data/split

# 2) 전이 학습 1차 (MobileNetV3 Small, 사전 학습 가중치에서 시작)
python ml/fault/train.py --data ml/fault/data/split --out ml/fault/runs/v1
```

- 결과: `runs/v1/model.pt`, `runs/v1/metrics.json` (종류별 정확도, 혼동 행렬)
- 사진이 모이기 전이라 1차 학습은 아직 돌리지 않음

## 내려받기 스크립트 (`download_train.py`)

- 받는 곳: `ml/fault/data/raw/<고장 종류>/`, 받은 목록은 `raw/.downloaded.json`
- 건너뛰는 것: 고장 종류 목록에 없는 폴더, 사진이 아닌 파일, 이미 받은 사진
- 같은 자전거 묶음
  - 폰 사진 이름(`20261229_153012.jpg`)은 `_`를 `-`로 바꿈 (날짜가 묶음 번호로 읽히지 않게)
  - 촬영 시각(EXIF)이 90초 안으로 이어지는 사진끼리 같은 묶음 번호(`t촬영시각_`)를 붙임 (`--gap`으로 조정)
  - 이름이 이미 `b012_1.jpg`처럼 묶음 번호로 시작하면 그대로 둠
  - 촬영 시각이 없으면 한 장이 한 묶음 ⇒ 사진을 줄일 때 촬영 정보가 남는 방식 쓰기
- `labels.csv`: 새 사진 줄만 추가 (`source`는 이름이 `public`으로 시작하면 public, 아니면 self), 공개 이미지의 `license`는 직접 채우기
- 끝나면 종류별 장수와 최소 120장, 목표 200장 기준을 보여 줌
- `--dry-run`: 받지 않고 받을 장수와 건너뛸 까닭만 보기

## 공개 사진 정리 스크립트 (`prepare_public.py`)

> 직접 찍을 양을 줄이려고 공개 데이터 두 곳을 종류별 폴더로 정리 / 7종 라벨이 붙은 공개 데이터는 없음

| 출처 | 고르는 사진 | 넣는 곳 |
| --- | --- | --- |
| DelftBikes 바퀴, 체인과 기어 케이스, 브레이크, 안장, 핸들 손상 | 부품 상자를 둘레까지 잘라내기 | tire, chain, brake, saddle, basket |
| DelftBikes 페달 손상과 없음 | 부품 상자 잘라내기 (없음 = 페달 빠짐) | pedal |
| DelftBikes 잠금장치 | 기본은 뺌 (따릉이 단말기와 모양 다름) | `--with-lock`일 때만 lock |
| Roboflow 3곳 고장 사진 | 사진 전체를 `public/sort/`에 모은 뒤 손으로 나누기 | 대부분 other |

- 파일 이름: `publicdelft<번호>_<부품>-<상태>.jpg`, `publicrf<프로젝트>0001_1.jpg`
- Roboflow 폴더 이름: 프로젝트 이름을 영어 뜻 그대로 쓰고, 겹치면 올린 사람 이름을 붙임 (`broken-bicycle-ksj` = 망가진 자전거)
  - `download_train.py`가 source를 public으로 기록하고 이름을 바꾸지 않음
  - `split.py`가 같은 자전거에서 자른 사진을 한 묶음으로 나눔
- 종류당 최대 200장 (`--limit`), 긴 변 1024px로 줄여 저장, 48px보다 작은 부품 상자는 건너뜀
- 잠금장치와 바구니는 공개 사진이 거의 없어 직접 촬영 필요

```bash
# DelftBikes (data.4tu.nl에서 DelftBikes.zip을 받아 public_src/delft/에 풀기)
python ml/fault/prepare_public.py delft --images ml/fault/data/public_src/delft/<사진 폴더> --annotations ml/fault/data/public_src/delft/<주석 json> --inspect
python ml/fault/prepare_public.py delft --images ... --annotations ... --dry-run
python ml/fault/prepare_public.py delft --images ... --annotations ...

# Roboflow (로그인 뒤 YOLOv8 형식, 증강 없는 버전으로 받아 public_src/rf/<프로젝트>/에 풀기)
python ml/fault/prepare_public.py rf --export ml/fault/data/public_src/rf/broken-bike-detection --project broken-bike-detection
python ml/fault/prepare_public.py rf --export ml/fault/data/public_src/rf/broken-bicycle-ksj --project broken-bicycle-ksj
python ml/fault/prepare_public.py rf --export ml/fault/data/public_src/rf/broken-bicycle-2 --project broken-bicycle-2

# Supabase train/에 올리고 download_train.py로 받은 뒤, labels.csv 공개 사진 줄에 사용 조건 채우기
python ml/fault/prepare_public.py labels
```

- `--inspect`: DelftBikes 주석 모양, 부품 이름, 상태 값, 부품별 고장 종류를 보여 줌 (주석 형식이 달라도 읽도록 여러 형식 지원)

### 공개 사진 출처

| 출처 | 사용 조건 | 사용 방식 |
| --- | --- | --- |
| [DelftBikes](https://data.4tu.nl/datasets/c3d7e922-5777-4968-946e-e18c5fe99402/1) (O. S. Kayhan 외, 4TU.ResearchData, doi:10.4121/14866116) | CC BY-SA 4.0 | 부품 상자를 잘라 크기를 줄여 학습에 사용 |
| [Broken Bike Detection](https://universe.roboflow.com/project-2nc9g/broken-bike-detection) (Roboflow Universe) | CC BY 4.0 | 크기를 줄여 학습에 사용 |
| [망가진 자전거](https://universe.roboflow.com/ksj-l1zan/-qjk4k) (Roboflow Universe) | CC BY 4.0 | 크기를 줄여 학습에 사용 |
| [broken bicycle 2](https://universe.roboflow.com/university-g5jnl/broken-bicycle-2) (Roboflow Universe) | CC BY 4.0 | 크기를 줄여 학습에 사용 |

- 잘라낸 DelftBikes 사진을 다시 배포하면 CC BY-SA 4.0 그대로 (지금은 비공개 버킷에만 보관)
- 공개 사진은 따릉이가 아닌 일반 자전거라 시험 점수가 실제보다 좋아 보일 수 있음 ⇒ 따릉이 사진이 모이면 시험 세트는 따릉이 사진만 쓰는 쪽 검토
