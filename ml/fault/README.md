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
├── split/                ← split.py가 만드는 학습용 폴더 (train, val, test 아래 같은 종류별 폴더)
└── labels.csv            ← 사진마다 출처와 사용 조건 기록
```

- 사진 원본은 팀 공유 드라이브에 같은 구조로 보관하고, 학습할 때만 `ml/fault/data/raw/`로 내려받기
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

# 1) 학습, 검증, 시험 나누기 (묶음 번호 기준, 8:1:1)
python ml/fault/split.py --raw ml/fault/data/raw --out ml/fault/data/split

# 2) 전이 학습 1차 (MobileNetV3 Small, 사전 학습 가중치에서 시작)
python ml/fault/train.py --data ml/fault/data/split --out ml/fault/runs/v1
```

- 결과: `runs/v1/model.pt`, `runs/v1/metrics.json` (종류별 정확도, 혼동 행렬)
- 사진이 모이기 전이라 1차 학습은 아직 돌리지 않음
