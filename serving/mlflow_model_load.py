import logging
import os
import urllib.request
from pathlib import Path
from typing import Any

import cloudpickle
import mlflow
import mlflow.sklearn

from serving.constant import (
    CHAMPION_MODEL_IDS,
    FINAL_TEST_STAGE_TAG,
    MLFLOW_EXPERIMENT_NAME,
    MODEL_STORAGE_BASE_URL,
    TARGET_COLUMNS,
)

logger = logging.getLogger(__name__)


def _find_latest_final_test_run(target: str, experiment_name: str = MLFLOW_EXPERIMENT_NAME) -> tuple[str, str]:
    """
    (target에 해당하는) 타깃별 챔피언 모델이 로깅된 가장 최근 FinalTest_{target} run을 찾는다.
    ensemble.ipynb의 get_best_params_from_mlflow와 동일한 search_runs 패턴을 사용한다.
    반환값: (run_id, model_type_tag)
    """
    experiment = mlflow.get_experiment_by_name(experiment_name)
    if experiment is None:
        raise RuntimeError(f"MLflow 실험 '{experiment_name}'을 찾을 수 없습니다.")

    runs = mlflow.search_runs(
        experiment_ids=[experiment.experiment_id],
        filter_string=f"tags.stage = '{FINAL_TEST_STAGE_TAG}' and tags.target = '{target}'",
        order_by=["start_time DESC"],
        max_results=1,
    )

    if runs.empty:
        raise RuntimeError(f"'{target}'에 대한 FinalTest run을 찾을 수 없습니다. ensemble.ipynb의 최종 테스트 셀을 먼저 실행해야 합니다.")

    run_id = runs.iloc[0]["run_id"]
    model_type = runs.iloc[0].get("tags.model", "unknown")
    return run_id, model_type


def _get_logged_model_id(run_id: str) -> str:
    """
    MLflow 3.x는 mlflow.sklearn.log_model(..., name=...)로 로깅한 모델을 기존
    runs:/{run_id}/{artifact_path} 방식이 아니라 별도의 "Logged Model" 리소스로
    저장한다 (run.outputs.model_outputs[i].model_id). runs:/ URI로 다운로드를
    시도하면 "Failed to download artifacts from path 'model'"로 조용히 실패하므로
    반드시 이 model_id를 거쳐 models:/{model_id} 형태로 로드해야 한다.
    """
    run = mlflow.get_run(run_id)
    model_outputs = run.outputs.model_outputs if run.outputs else []
    if not model_outputs:
        raise RuntimeError(f"run_id={run_id}에 로깅된 모델이 없습니다 (outputs.model_outputs 비어있음).")
    return model_outputs[0].model_id


def _load_champion_models_from_mlflow() -> dict[str, Any]:
    """MLflow 기록 서버에서 타깃별 최신 FinalTest run을 찾아 모델을 불러온다."""
    models: dict[str, Any] = {}

    for target in TARGET_COLUMNS:
        run_id, model_type = _find_latest_final_test_run(target)
        model_id = _get_logged_model_id(run_id)
        model = mlflow.sklearn.load_model(f"models:/{model_id}")
        models[target] = model
        logger.info(
            "[챔피언 모델 로드 완료] target=%s, model=%s, run_id=%s, model_id=%s",
            target, model_type, run_id, model_id,
        )

    return models


def _download_model_file(model_id: str, cache_dir: Path) -> Path:
    """Supabase Storage 공개 주소에서 model.pkl을 받아 캐시에 저장한다. 이미 있으면 다시 받지 않는다."""
    path = cache_dir / f"{model_id}.pkl"
    if path.exists():
        return path

    base_url = os.getenv("MODEL_STORAGE_BASE_URL", MODEL_STORAGE_BASE_URL).rstrip("/")
    url = f"{base_url}/{model_id}/artifacts/model.pkl"
    tmp_path = path.with_suffix(".part")
    with urllib.request.urlopen(url, timeout=120) as response, open(tmp_path, "wb") as f:
        while chunk := response.read(1024 * 1024):
            f.write(chunk)
    tmp_path.replace(path)
    return path


def _load_champion_models_from_storage() -> dict[str, Any]:
    """
    MLflow 기록 서버 없이 CHAMPION_MODEL_IDS에 고정된 모델 파일을 바로 불러온다.
    모델은 mlflow.sklearn이 cloudpickle로 저장한 파일이라 cloudpickle로 그대로 읽는다.
    (노트북에서 정의한 ManualStackingRegressor가 mlflow를 참조하므로 mlflow 패키지는 설치돼 있어야 한다.)
    """
    cache_dir = Path(os.getenv("MODEL_CACHE_DIR", Path.home() / ".cache" / "seoul_bike_models"))
    cache_dir.mkdir(parents=True, exist_ok=True)

    models: dict[str, Any] = {}
    for target in TARGET_COLUMNS:
        model_id = CHAMPION_MODEL_IDS[target]
        path = _download_model_file(model_id, cache_dir)
        with open(path, "rb") as f:
            models[target] = cloudpickle.load(f)
        logger.info("[챔피언 모델 로드 완료] target=%s, model_id=%s (Storage 직접 로드)", target, model_id)

    return models


def load_champion_models() -> dict[str, Any]:
    """
    타깃별 챔피언 모델을 불러와 {target_name: fitted_model} dict로 반환한다.
    FastAPI startup(lifespan)에서 한 번 호출해 app.state에 캐싱해두고 재사용한다.

    MLFLOW_TRACKING_URI가 있으면 MLflow 기록 서버에서 최신 모델을 찾고,
    없으면 constant.CHAMPION_MODEL_IDS의 모델 파일을 Supabase Storage에서 바로 받는다.
    """
    if os.getenv("MLFLOW_TRACKING_URI"):
        return _load_champion_models_from_mlflow()
    return _load_champion_models_from_storage()
