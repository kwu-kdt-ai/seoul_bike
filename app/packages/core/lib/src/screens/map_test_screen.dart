import 'dart:async';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:kakao_map_sdk/kakao_map_sdk.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/station_api.dart';
import '../api/station_models.dart';
import '../theme/tokens.dart';
import '../widgets/stock_badge.dart';

/// 카카오 네이티브 앱 키. 저장소에 넣지 않고 실행할 때 넘김:
/// flutter run --dart-define=KAKAO_NATIVE_APP_KEY=<네이티브 앱 키>
const kakaoNativeAppKey = String.fromEnvironment('KAKAO_NATIVE_APP_KEY');

/// 지도를 처음 비출 곳 (마포, 영등포, 강서, 송파가 함께 보이는 서울 가운데)
const _seoulCenter = LatLng(37.5450, 126.9700);

/// 핀을 올리는 방식
enum MapPinMode {
  /// 일반 핀 (회전, 이동 가능)
  normal('일반 핀'),

  /// LOD 핀 (많은 핀을 한 번에 보여 주는 방식)
  lod('LOD 핀');

  const MapPinMode(this.label);

  final String label;
}

/// 카카오 지도 기기 시험 화면 (이슈 #76).
///
/// 2주차 지도 화면(#60, #61) 전에 kakao_map_sdk를 실제 폰에서 확인하는 임시 화면:
/// 지도 표시, 4개 자치구 전체 대여소 핀, 재고 상태 색, 핀 선택과 예상 재고, 내 위치, 키 해시.
/// 시험이 끝나 실제 지도 화면이 생기면 지운다.
class SbMapTestScreen extends StatefulWidget {
  const SbMapTestScreen({super.key, required this.client});

  final ApiClient client;

  @override
  State<SbMapTestScreen> createState() => _SbMapTestScreenState();
}

class _SbMapTestScreenState extends State<SbMapTestScreen> {
  late final StationApi _stations = StationApi(widget.client);
  final _clock = Stopwatch();

  bool _sdkReady = false;
  String? _hashKey;
  String? _error;
  KakaoMapController? _map;
  int? _mapReadyMs;

  List<Station> _stationList = const [];
  final List<Poi> _pois = [];
  final List<LodPoi> _lodPois = [];
  final Map<StockStatus, PoiStyle> _styles = {};
  MapPinMode _mode = MapPinMode.normal;
  bool _pinsBusy = false;
  int? _pinsMs;
  int _pinCount = 0;

  Poi? _myLocationPoi;
  String? _locationNote;

  @override
  void initState() {
    super.initState();
    _initSdk();
  }

  Future<void> _initSdk() async {
    if (kakaoNativeAppKey.isEmpty) {
      setState(() => _error = '네이티브 앱 키가 없어요. --dart-define=KAKAO_NATIVE_APP_KEY=... 로 실행해 주세요.');
      return;
    }
    try {
      await KakaoMapSdk.instance.initialize(kakaoNativeAppKey);
      final hash = await KakaoMapSdk.instance.hashKey();
      if (!mounted) return;
      setState(() {
        _hashKey = hash;
        _sdkReady = true;
      });
      _clock.start();
    } catch (e) {
      if (mounted) setState(() => _error = '카카오 지도 초기화 실패: $e');
    }
  }

  Future<void> _onMapReady(KakaoMapController controller) async {
    _map = controller;
    setState(() => _mapReadyMs = _clock.elapsedMilliseconds);
    await _buildStyles();
    await _loadStations();
  }

  void _onMapError(Error error) {
    final message = error is KakaoAuthError
        ? '카카오 인증 실패 (코드 ${error.code}): ${error.message ?? ''}\n401이면 키 해시, 403이면 콘솔의 카카오맵 사용 설정 확인'
        : '지도 오류: $error';
    if (mounted) setState(() => _error = message);
  }

  /// 재고 상태 네 가지 색의 동그란 핀 (가운데 흰 테두리)
  Future<void> _buildStyles() async {
    for (final s in StockStatus.values) {
      final icon = await KImage.fromWidget(
        Container(
          decoration: BoxDecoration(
            color: s.dot,
            shape: BoxShape.circle,
            border: Border.all(color: SbColors.card, width: 3),
          ),
        ),
        const Size(26, 26),
        context: mounted ? context : null,
      );
      _styles[s] = PoiStyle(icon: icon, anchor: const KPoint(0.5, 0.5));
    }
  }

  Future<void> _loadStations() async {
    try {
      final list = await _stations.stations();
      _stationList = list.where((s) => s.hasLocation).toList();
      await _drawPins();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = '대여소 목록을 불러오지 못했어요: ${e.message}');
    }
  }

  Future<void> _clearPins() async {
    final map = _map;
    if (map == null) return;
    for (final p in _pois) {
      await map.labelLayer.removePoi(p);
    }
    for (final p in _lodPois) {
      await map.lodLabelLayer.removeLodPoi(p);
    }
    _pois.clear();
    _lodPois.clear();
  }

  /// 전체 대여소 핀 올리기, 걸린 시간 재기
  Future<void> _drawPins() async {
    final map = _map;
    if (map == null || _pinsBusy) return;
    setState(() => _pinsBusy = true);
    await _clearPins();
    final sw = Stopwatch()..start();
    for (final s in _stationList) {
      final status = StockStatus.fromLabel(s.stockLevel) ?? StockStatus.mid;
      final style = _styles[status]!;
      final position = LatLng(s.lat!, s.lon!);
      void onClick() => _openStation(s);
      if (_mode == MapPinMode.normal) {
        _pois.add(await map.labelLayer.addPoi(position, style: style, onClick: onClick));
      } else {
        _lodPois.add(await map.lodLabelLayer.addLodPoi(position, style: style, onClick: onClick));
      }
    }
    sw.stop();
    if (!mounted) return;
    setState(() {
      _pinsBusy = false;
      _pinsMs = sw.elapsedMilliseconds;
      _pinCount = _pois.length + _lodPois.length;
    });
  }

  Future<void> _switchMode(MapPinMode mode) async {
    if (mode == _mode || _pinsBusy) return;
    setState(() => _mode = mode);
    await _drawPins();
  }

  Future<void> _showMyLocation() async {
    final map = _map;
    if (map == null) return;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        setState(() => _locationNote = '폰의 위치 서비스가 꺼져 있어요.');
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        setState(() => _locationNote = '위치 권한을 거절해서 내 위치 없이 지도를 써요.');
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)),
      );
      final here = LatLng(pos.latitude, pos.longitude);
      final old = _myLocationPoi;
      if (old != null) await map.labelLayer.removePoi(old);
      final style = PoiStyle(
        icon: await KImage.fromWidget(
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF2563EB),
              shape: BoxShape.circle,
              border: Border.all(color: SbColors.card, width: 4),
            ),
          ),
          const Size(30, 30),
          context: mounted ? context : null,
        ),
        anchor: const KPoint(0.5, 0.5),
      );
      _myLocationPoi = await map.labelLayer.addPoi(here, style: style, rank: 1000);
      await map.moveCamera(CameraUpdate.newCenterPosition(here, zoomLevel: 15));
      if (mounted) setState(() => _locationNote = '내 위치 표시 (정확도 약 ${pos.accuracy.round()}m)');
    } catch (e) {
      if (mounted) setState(() => _locationNote = '내 위치를 가져오지 못했어요: $e');
    }
  }

  Future<void> _openStation(Station s) async {
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(SbRadius.sheet))),
      builder: (context) => _StationSheet(station: s, api: _stations),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('지도 시험')),
      body: Column(
        children: [
          _StatusPanel(
            hashKey: _hashKey,
            mapReadyMs: _mapReadyMs,
            stationCount: _stationList.length,
            pinCount: _pinCount,
            pinsMs: _pinsMs,
            pinsBusy: _pinsBusy,
            mode: _mode,
            onMode: _switchMode,
            onMyLocation: _map == null ? null : _showMyLocation,
            locationNote: _locationNote,
            error: _error,
          ),
          Expanded(
            child: _sdkReady
                ? KakaoMap(
                    option: const KakaoMapOption(position: _seoulCenter, zoomLevel: 11),
                    onMapReady: _onMapReady,
                    onMapError: _onMapError,
                  )
                : Center(child: Text(_error == null ? '카카오 지도 준비 중' : '지도를 띄울 수 없어요', style: SbText.caption)),
          ),
        ],
      ),
    );
  }
}

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({
    required this.hashKey,
    required this.mapReadyMs,
    required this.stationCount,
    required this.pinCount,
    required this.pinsMs,
    required this.pinsBusy,
    required this.mode,
    required this.onMode,
    required this.onMyLocation,
    required this.locationNote,
    required this.error,
  });

  final String? hashKey;
  final int? mapReadyMs;
  final int stationCount;
  final int pinCount;
  final int? pinsMs;
  final bool pinsBusy;
  final MapPinMode mode;
  final ValueChanged<MapPinMode> onMode;
  final VoidCallback? onMyLocation;
  final String? locationNote;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final lines = <String>[
      '지도 준비: ${mapReadyMs == null ? '기다리는 중' : '$mapReadyMs ms'}',
      '대여소 $stationCount곳, 핀 $pinCount개 (${mode.label})'
          '${pinsBusy
              ? ', 올리는 중'
              : pinsMs == null
              ? ''
              : ', $pinsMs ms'}',
    ];
    return Container(
      width: double.infinity,
      color: SbColors.card,
      padding: const EdgeInsets.all(SbSpace.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final l in lines) Text(l, style: SbText.bodySmall),
          if (hashKey != null)
            Row(
              children: [
                Expanded(child: Text('키 해시: $hashKey', style: SbText.captionSmall)),
                TextButton(
                  onPressed: () => Clipboard.setData(ClipboardData(text: hashKey!)),
                  child: const Text('복사'),
                ),
              ],
            ),
          const SizedBox(height: SbSpace.xs),
          Wrap(
            spacing: SbSpace.s,
            runSpacing: SbSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final m in MapPinMode.values)
                ChoiceChip(label: Text(m.label), selected: m == mode, onSelected: pinsBusy ? null : (_) => onMode(m)),
              OutlinedButton(onPressed: onMyLocation, child: const Text('내 위치')),
            ],
          ),
          if (locationNote != null) Text(locationNote!, style: SbText.captionSmall),
          if (error != null) Text(error!, style: SbText.captionSmall.copyWith(color: SbColors.danger)),
        ],
      ),
    );
  }
}

/// 핀을 누르면 뜨는 시트: 지금 대수와 다음 정시 예상 재고
class _StationSheet extends StatefulWidget {
  const _StationSheet({required this.station, required this.api});

  final Station station;
  final StationApi api;

  @override
  State<_StationSheet> createState() => _StationSheetState();
}

class _StationSheetState extends State<_StationSheet> {
  late final Future<StockForecast> _forecast = widget.api.forecast(widget.station.stationId);

  @override
  Widget build(BuildContext context) {
    final s = widget.station;
    final status = StockStatus.fromLabel(s.stockLevel);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(SbSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(s.name, style: SbText.sectionTitle)),
                if (status != null) StockBadge(status),
              ],
            ),
            if (s.districtName != null) Text(s.districtName!, style: SbText.caption),
            const SizedBox(height: SbSpace.m),
            Text('지금 ${s.totalBikes}대 / 거치대 ${s.capacity}개', style: SbText.body),
            const SizedBox(height: SbSpace.s),
            FutureBuilder<StockForecast>(
              future: _forecast,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return Text('1시간 뒤 예상 재고 계산 중', style: SbText.caption);
                }
                if (snap.hasError) {
                  final e = snap.error;
                  final code = e is ApiException ? e.statusCode : null;
                  return Text(
                    code == 503 ? '예상 재고를 계산하지 못해 지금 대수만 보여 줘요 (503)' : '예상 재고를 불러오지 못했어요: $e',
                    style: SbText.caption,
                  );
                }
                final f = snap.data!;
                return Text('1시간 뒤 예상 ${f.predictedBikes}대 (${f.predictedStatus})', style: SbText.bodyStrong);
              },
            ),
          ],
        ),
      ),
    );
  }
}
