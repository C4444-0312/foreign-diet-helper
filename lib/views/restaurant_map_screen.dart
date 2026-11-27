import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RestaurantItem {
  final String id;
  final String name;
  final String nameLower;
  final String countryCode;
  final String flag;
  final String address;
  final LatLng point;
  final Map<String, dynamic> operatingHours;
  bool isOpen;

  _RestaurantItem({
    required this.id,
    required this.name,
    required this.nameLower,
    required this.countryCode,
    required this.flag,
    required this.address,
    required this.point,
    required this.operatingHours,
    required this.isOpen,
  });
}

class _CountryOption {
  final String code;
  final String name;
  final String flag;

  const _CountryOption({
    required this.code,
    required this.name,
    required this.flag,
  });
}

class RestaurantMapScreen extends StatefulWidget {
  const RestaurantMapScreen({super.key});

  @override
  State<RestaurantMapScreen> createState() => _RestaurantMapScreenState();
}

class _RestaurantMapScreenState extends State<RestaurantMapScreen>
    with TickerProviderStateMixin {
  final MapController _mapController = MapController();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  Timer? _searchDebounce;
  Timer? _mapUpdateDebounce;

  // 強型別快取資料，減少重複 Map 查詢與字串解析
  List<_RestaurantItem> _allRestaurants = [];
  List<_RestaurantItem> _filteredRestaurants = [];
  DateTime? _lastOpenStatusCheck;

  // 局部更新圖層，縮放與定位時不觸發整頁 setState
  final ValueNotifier<List<Marker>> _restaurantMarkersNotifier =
      ValueNotifier<List<Marker>>(const []);
  final ValueNotifier<LatLng?> _userPositionNotifier =
      ValueNotifier<LatLng?>(null);

  bool _isLoading = true;
  bool _isLocating = false;

  // 當前地圖相機視野與縮放層級
  double _currentZoom = 14.0;
  LatLngBounds? _visibleBounds;

  // 篩選狀態
  String _selectedCountryFilter = 'All';
  bool _isFilterOpen = false;
  bool _onlyShowOpen = false;
  String _searchQuery = '';

  // 點擊店家
  _RestaurantItem? _selectedRestaurant;

  // 多國語系
  String _currentLanguage = 'English';
  Map<String, dynamic> _localizedStrings = {};

  // 定位串流
  StreamSubscription<Position>? _positionStreamSubscription;
  double _currentHeading = 0.0;
  bool _isTrackingUser = false;

  static const List<_CountryOption> _countryList = [
    _CountryOption(code: 'All', name: 'All', flag: '🌐'),
    _CountryOption(code: 'JP', name: 'Japanese', flag: '🇯🇵'),
    _CountryOption(code: 'KR', name: 'Korean', flag: '🇰🇷'),
    _CountryOption(code: 'IN', name: 'India', flag: '🇮🇳'),
    _CountryOption(code: 'PH', name: 'Filipino', flag: '🇵🇭'),
    _CountryOption(code: 'MY', name: 'Malaysian', flag: '🇲🇾'),
    _CountryOption(code: 'TH', name: 'Thai', flag: '🇹🇭'),
    _CountryOption(code: 'VN', name: 'Vietnamese', flag: '🇻🇳'),
    _CountryOption(code: 'ID', name: 'Indonesian', flag: '🇮🇩'),
  ];

  static const List<String> _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  void initState() {
    super.initState();
    _loadTranslations();
    _fetchRestaurantsData();
    _locateUser(moveToPosition: false);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _mapUpdateDebounce?.cancel();
    _searchFocusNode.dispose();
    _positionStreamSubscription?.cancel();
    _searchController.dispose();
    _restaurantMarkersNotifier.dispose();
    _userPositionNotifier.dispose();
    super.dispose();
  }

  Future<void> _loadTranslations() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _currentLanguage = prefs.getString('user_language') ?? 'English';
      if (!mounted) return;
      final String jsonContent = await DefaultAssetBundle.of(
        context,
      ).loadString('assets/lang/translations.json');
      final Map<String, dynamic> totalMap = json.decode(jsonContent);
      if (mounted && totalMap.containsKey(_currentLanguage)) {
        setState(() {
          _localizedStrings = totalMap[_currentLanguage];
        });
      }
    } catch (e) {
      debugPrint("❌ 載入地圖語系失敗: $e");
    }
  }

  String _t(String key) => _localizedStrings[key] ?? key;

  // ==================== 🕒 營業時間精準判斷 ====================
  bool isRestaurantOpenNow(
    Map<String, dynamic>? operatingHours, {
    DateTime? customNow,
  }) {
    if (operatingHours == null || operatingHours.isEmpty) return false;

    final now = customNow ?? DateTime.now();
    final int todayWeekdayIdx = now.weekday;
    final int yesterdayWeekdayIdx =
        (todayWeekdayIdx == 1) ? 7 : todayWeekdayIdx - 1;

    final String todayKey = _weekdays[todayWeekdayIdx - 1];
    final String yesterdayKey = _weekdays[yesterdayWeekdayIdx - 1];
    final int currentMinutes = now.hour * 60 + now.minute;

    final List<dynamic> todayPeriods = operatingHours[todayKey] ?? [];
    for (var period in todayPeriods) {
      final String p = period.toString().trim();
      if (p == '24 小時營業' ||
          p == '24小時營業' ||
          p.toLowerCase().contains('24 hour')) {
        return true;
      }
      if (p == '休息' || p.isEmpty) continue;

      final clean =
          p.replaceAll('~', '-').replaceAll('–', '-').replaceAll('—', '-');
      if (clean.contains('-')) {
        final parts = clean.split('-');
        if (parts.length == 2) {
          try {
            final s = parts[0].trim().split(':');
            final e = parts[1].trim().split(':');
            final startMins = int.parse(s[0]) * 60 + int.parse(s[1]);
            final endMins = int.parse(e[0]) * 60 + int.parse(e[1]);

            if (startMins <= endMins) {
              if (currentMinutes >= startMins && currentMinutes < endMins) {
                return true;
              }
            } else {
              if (currentMinutes >= startMins) return true;
            }
          } catch (_) {}
        }
      }
    }

    final List<dynamic> yesterdayPeriods = operatingHours[yesterdayKey] ?? [];
    for (var period in yesterdayPeriods) {
      final String p = period.toString().trim();
      final clean =
          p.replaceAll('~', '-').replaceAll('–', '-').replaceAll('—', '-');
      if (clean.contains('-')) {
        final parts = clean.split('-');
        if (parts.length == 2) {
          try {
            final s = parts[0].trim().split(':');
            final e = parts[1].trim().split(':');
            final startMins = int.parse(s[0]) * 60 + int.parse(s[1]);
            final endMins = int.parse(e[0]) * 60 + int.parse(e[1]);

            if (startMins > endMins && currentMinutes < endMins) return true;
          } catch (_) {}
        }
      }
    }

    return false;
  }

  void _refreshOpenStatusIfNeeded({bool force = false}) {
    final now = DateTime.now();
    if (!force &&
        _lastOpenStatusCheck != null &&
        now.difference(_lastOpenStatusCheck!).inSeconds < 60) {
      return;
    }
    _lastOpenStatusCheck = now;
    for (final shop in _allRestaurants) {
      shop.isOpen = isRestaurantOpenNow(shop.operatingHours, customNow: now);
    }
  }

  String getTodayHoursDisplay(Map<String, dynamic>? operatingHours) {
    if (operatingHours == null || operatingHours.isEmpty) {
      return _t('closed_day');
    }
    final int todayWeekdayIdx = DateTime.now().weekday;
    final String todayKey = _weekdays[todayWeekdayIdx - 1];
    final List<dynamic> periods = operatingHours[todayKey] ?? [];
    if (periods.isEmpty) return _t('closed_day');

    return periods.map((p) {
      final str = p.toString().trim();
      if (str == '24 小時營業' || str == '24小時營業') return _t('open_24_hours');
      if (str == '休息') return _t('closed_day');
      return str;
    }).join(' , ');
  }

  Future<void> _fetchRestaurantsData() async {
    try {
      final snapshot = await _firestore.collection('restaurant').get();
      final now = DateTime.now();
      final List<_RestaurantItem> tempList = [];

      for (var doc in snapshot.docs) {
        final data = doc.data();
        final GeoPoint? geoPoint = data['location'] as GeoPoint?;
        if (geoPoint == null) continue;

        final String name = (data['name'] ?? '').toString();
        final String rawCode = (data['country_code'] ?? 'All').toString().trim();
        final String countryCode =
            rawCode.toLowerCase() == 'all' ? 'All' : rawCode.toUpperCase();
        final Map<String, dynamic> opHours =
            (data['operating_hours'] as Map<String, dynamic>?) ?? {};

        tempList.add(
          _RestaurantItem(
            id: doc.id,
            name: name,
            nameLower: name.toLowerCase(),
            countryCode: countryCode,
            flag: getFlagEmoji(countryCode),
            address: (data['address'] ?? '未提供地址').toString(),
            point: LatLng(geoPoint.latitude, geoPoint.longitude),
            operatingHours: opHours,
            isOpen: isRestaurantOpenNow(opHours, customNow: now),
          ),
        );
      }

      if (!mounted) return;
      _allRestaurants = tempList;
      _lastOpenStatusCheck = now;
      _applyFilters();
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
      debugPrint("Firebase 讀取錯誤: $e");
    }
  }

  // 篩選條件或搜尋變更時呼叫
  void _applyFilters() {
    _mapUpdateDebounce?.cancel();
    _refreshOpenStatusIfNeeded();
    final String queryLower = _searchQuery.trim().toLowerCase();

    final List<_RestaurantItem> filtered = _allRestaurants.where((shop) {
      if (_selectedCountryFilter != 'All' &&
          shop.countryCode != _selectedCountryFilter) {
        return false;
      }
      if (queryLower.isNotEmpty && !shop.nameLower.contains(queryLower)) {
        return false;
      }
      if (_onlyShowOpen && !shop.isOpen) {
        return false;
      }
      return true;
    }).toList();

    _filteredRestaurants = filtered;
    _rebuildMarkersOnly();

    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  // 僅局部更新 MarkerLayer（保留視野裁剪與輕量繪製，全程直接顯示各國國旗）
  void _rebuildMarkersOnly() {
    if (!mounted) return;

    // 1. 固定 3 段尺寸，兼顧縮小時的畫面清爽度與 Emoji 字型快取
    final double markerSize;
    final double flagFontSize;
    final bool showStatusDot;

    if (_currentZoom >= 14.0) {
      markerSize = 44.0;
      flagFontSize = 20.0;
      showStatusDot = true;
    } else if (_currentZoom >= 11.5) {
      markerSize = 34.0;
      flagFontSize = 15.0;
      showStatusDot = true;
    } else {
      markerSize = 26.0;
      flagFontSize = 12.0;
      showStatusDot = false;
    }

    // 2. 視野裁剪（僅在邊界有效時啟用，向外多留 35% 緩衝區避免拖曳閃爍）
    final LatLngBounds? bounds = _visibleBounds;
    double? minLat, maxLat, minLng, maxLng;
    if (bounds != null &&
        bounds.north > bounds.south &&
        bounds.east > bounds.west) {
      final double latPad = (bounds.north - bounds.south) * 0.35;
      final double lngPad = (bounds.east - bounds.west) * 0.35;
      minLat = bounds.south - latPad;
      maxLat = bounds.north + latPad;
      minLng = bounds.west - lngPad;
      maxLng = bounds.east + lngPad;
    }

    final List<Marker> markers = [];
    final String? selectedId = _selectedRestaurant?.id;
    _RestaurantItem? selectedShopToDrawLast;

    for (final shop in _filteredRestaurants) {
      if (shop.id == selectedId) {
        selectedShopToDrawLast = shop;
        continue;
      }
      if (minLat != null) {
        final double lat = shop.point.latitude;
        final double lng = shop.point.longitude;
        if (lat < minLat || lat > maxLat! || lng < minLng! || lng > maxLng!) {
          continue;
        }
      }
      markers.add(
        _buildRestaurantMarker(
          shop,
          markerSize: markerSize,
          flagFontSize: flagFontSize,
          showStatusDot: showStatusDot,
          isSelected: false,
        ),
      );
    }

    // 選中的餐廳永遠繪製在最上層
    if (selectedShopToDrawLast != null) {
      markers.add(
        _buildRestaurantMarker(
          selectedShopToDrawLast,
          markerSize: (markerSize + 6).clamp(32.0, 50.0),
          flagFontSize: flagFontSize + 2,
          showStatusDot: true,
          isSelected: true,
        ),
      );
    }

    _restaurantMarkersNotifier.value = markers;
  }

  Marker _buildRestaurantMarker(
    _RestaurantItem shop, {
    required double markerSize,
    required double flagFontSize,
    required bool showStatusDot,
    required bool isSelected,
  }) {
    final bool isOpen = shop.isOpen;

    return Marker(
      point: shop.point,
      width: markerSize,
      height: markerSize,
      alignment: Alignment.center,
      rotate: true,
      child: GestureDetector(
        onTap: () => _onMarkerTapped(shop),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFFEBE5FF)
                : (isOpen ? Colors.white : const Color(0xFFF3F4F6)),
            shape: BoxShape.circle,
            border: Border.all(
              color: isSelected
                  ? const Color(0xFF5F33E1)
                  : (isOpen
                      ? const Color(0xFF10B981)
                      : const Color(0xFFD1D5DB)),
              width: isSelected ? 2.5 : 1.4,
            ),
            // 僅對選中地標繪製陰影，大幅減少每幀 GPU 模糊負擔
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: const Color(0xFF5F33E1).withValues(alpha: 0.4),
                      blurRadius: 8,
                      spreadRadius: 1,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Text(
                shop.flag,
                style: TextStyle(fontSize: flagFontSize),
              ),
              // 以純半透明圓形覆蓋取代 Opacity Widget，避免觸發 GPU saveLayer
              if (!isOpen && !isSelected)
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.55),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              if (showStatusDot)
                Positioned(
                  top: 1,
                  right: 1,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: isOpen
                          ? const Color(0xFF10B981)
                          : const Color(0xFF9CA3AF),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.0),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Marker _buildUserLocationMarker(LatLng pos) {
    return Marker(
      point: pos,
      width: 32,
      height: 32,
      alignment: Alignment.center,
      rotate: true,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF5F33E1).withValues(alpha: 0.2),
          shape: BoxShape.circle,
        ),
        padding: const EdgeInsets.all(4),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF5F33E1),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2.5),
          ),
        ),
      ),
    );
  }

  void _animatedMapMove(LatLng destLocation, double destZoom) {
    final latTween = Tween<double>(
      begin: _mapController.camera.center.latitude,
      end: destLocation.latitude,
    );
    final lngTween = Tween<double>(
      begin: _mapController.camera.center.longitude,
      end: destLocation.longitude,
    );
    final zoomTween = Tween<double>(
      begin: _mapController.camera.zoom,
      end: destZoom,
    );

    final AnimationController controller = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );

    final Animation<double> animation = CurvedAnimation(
      parent: controller,
      curve: Curves.fastOutSlowIn,
    );

    controller.addListener(() {
      _mapController.move(
        LatLng(latTween.evaluate(animation), lngTween.evaluate(animation)),
        zoomTween.evaluate(animation),
      );
    });

    animation.addStatusListener((status) {
      if (status == AnimationStatus.completed ||
          status == AnimationStatus.dismissed) {
        controller.dispose();
        if (mounted) {
          _currentZoom = _mapController.camera.zoom;
          _visibleBounds = _mapController.camera.visibleBounds;
          _rebuildMarkersOnly();
        }
      }
    });

    controller.forward();
  }

  void _onMarkerTapped(_RestaurantItem shop) {
    _isTrackingUser = false;
    setState(() {
      _selectedRestaurant = shop;
    });
    _rebuildMarkersOnly();
    _animatedMapMove(shop.point, 16.5);
  }

  Future<void> _locateUser({bool moveToPosition = true}) async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (moveToPosition) _showSnackBar(_t('gps_disabled'));
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        if (moveToPosition) _showSnackBar(_t('location_permission_denied'));
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      if (moveToPosition) {
        _showSnackBar(_t('location_permission_permanently_denied'));
      }
      return;
    }

    if (moveToPosition) {
      setState(() => _isLocating = true);
    }

    try {
      Position? lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null && mounted) {
        final LatLng quickPos = LatLng(lastKnown.latitude, lastKnown.longitude);
        _userPositionNotifier.value = quickPos;
        if (moveToPosition) {
          _animatedMapMove(quickPos, 16.0);
        }
      }

      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 5),
        ),
      );

      if (!mounted) return;
      final LatLng userLatLng = LatLng(position.latitude, position.longitude);
      _currentHeading = position.heading;
      _userPositionNotifier.value = userLatLng;

      if (moveToPosition) {
        setState(() {
          _isLocating = false;
          _isTrackingUser = true;
          _selectedRestaurant = null;
        });
        _animatedMapMove(userLatLng, 16.5);
        _startLocationUpdates();
      } else if (_isLocating) {
        setState(() => _isLocating = false);
      }
    } catch (e) {
      if (mounted) setState(() => _isLocating = false);
      if (moveToPosition) _showSnackBar('${_t('location_error')}$e');
    }
  }

  void _startLocationUpdates() {
    _positionStreamSubscription?.cancel();
    const LocationSettings locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 2,
    );

    _positionStreamSubscription =
        Geolocator.getPositionStream(locationSettings: locationSettings).listen(
      (Position position) {
        if (!mounted) return;

        final LatLng newPos = LatLng(position.latitude, position.longitude);
        _currentHeading = position.heading;
        // 僅更新藍點圖層，完全不重繪餐廳地標
        _userPositionNotifier.value = newPos;

        if (_isTrackingUser) {
          _mapController.moveAndRotate(
            newPos,
            _mapController.camera.zoom,
            _currentHeading,
          );
        }
      },
    );
  }

  void _showSnackBar(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  String getFlagEmoji(String countryCode) {
    try {
      if (countryCode.length != 2) return '🌐';
      final int firstLetter =
          countryCode.toUpperCase().codeUnitAt(0) - 0x41 + 0x1F1E6;
      final int secondLetter =
          countryCode.toUpperCase().codeUnitAt(1) - 0x41 + 0x1F1E6;
      return String.fromCharCode(firstLetter) +
          String.fromCharCode(secondLetter);
    } catch (e) {
      return '🌐';
    }
  }

  Future<void> _openGoogleMap(double lat, double lng) async {
    final Uri url = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
    );
    try {
      final bool launched = await launchUrl(
        url,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        await launchUrl(url, mode: LaunchMode.platformDefault);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('無法開啟地圖: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final double topPadding = MediaQuery.paddingOf(context).top;
    final bool hasSearchQuery = _searchQuery.trim().isNotEmpty;

    return Container(
      color: Colors.white,
      child: Stack(
        children: [
          // 🗺️ 1. 底層地圖
          Positioned.fill(
            child: RepaintBoundary(
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: const LatLng(22.9110, 120.2700),
                  initialZoom: 14.0,
                  minZoom: 7.0,
                  maxZoom: 18.0,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all,
                  ),
                  onMapReady: () {
                    _currentZoom = _mapController.camera.zoom;
                    _visibleBounds = _mapController.camera.visibleBounds;
                    _rebuildMarkersOnly();
                  },
                  onPositionChanged: (position, hasGesture) {
                    if (hasGesture && _isTrackingUser) {
                      setState(() => _isTrackingUser = false);
                    }
                    _currentZoom = position.zoom;
                    _visibleBounds = position.visibleBounds;

                    // 縮放或拖曳手勢期間不重建地標，等停頓 100ms 後再局部刷新
                    _mapUpdateDebounce?.cancel();
                    _mapUpdateDebounce = Timer(
                      const Duration(milliseconds: 100),
                      _rebuildMarkersOnly,
                    );
                  },
                  cameraConstraint: CameraConstraint.contain(
                    bounds: LatLngBounds(
                      const LatLng(21.5, 119.0),
                      const LatLng(26.0, 123.0),
                    ),
                  ),
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName:
                        'tw.edu.cjcu.csie.foreign_diet_helper',
                    keepBuffer: 4,
                    tileUpdateTransformer: TileUpdateTransformers.debounce(
                      const Duration(milliseconds: 100),
                    ),
                  ),
                  // 餐廳國旗標記圖層（獨立監聽，不觸發整頁重建）
                  ValueListenableBuilder<List<Marker>>(
                    valueListenable: _restaurantMarkersNotifier,
                    builder: (context, markers, child) =>
                        MarkerLayer(markers: markers),
                  ),
                  // 使用者 GPS 藍點圖層（獨立監聽）
                  ValueListenableBuilder<LatLng?>(
                    valueListenable: _userPositionNotifier,
                    builder: (context, pos, child) => MarkerLayer(
                      markers: pos == null
                          ? const []
                          : [_buildUserLocationMarker(pos)],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 🏷️ 頂部「餐廳地圖」標題列
          Positioned(
            top: topPadding + 8,
            left: 16,
            right: 16,
            child: Container(
              height: 40,
              alignment: Alignment.centerLeft,
              child: Text(
                _t('restaurant_map_title'),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1F2937),
                  shadows: [
                    Shadow(color: Colors.white, blurRadius: 8),
                  ],
                ),
              ),
            ),
          ),

          // 🌟 2. 畫面中間載入轉圈圈
          if (_isLoading || _isLocating)
            Positioned.fill(
              child: Container(
                color: Colors.black12,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [
                        BoxShadow(color: Colors.black12, blurRadius: 10),
                      ],
                    ),
                    child: const CircularProgressIndicator(
                      color: Color(0xFF5F33E1),
                    ),
                  ),
                ),
              ),
            ),

          // 🔍 3. 頂部店家搜尋列
          Positioned(
            top: topPadding + 52,
            left: 16,
            right: 16,
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE5E7EB), width: 0.8),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha((0.05 * 255).round()),
                    blurRadius: 2,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      focusNode: _searchFocusNode,
                      controller: _searchController,
                      onTapOutside: (_) => _searchFocusNode.unfocus(),
                      onChanged: (value) {
                        _searchQuery = value;
                        _searchDebounce?.cancel();
                        _searchDebounce = Timer(
                          const Duration(milliseconds: 150),
                          () {
                            if (mounted) _applyFilters();
                          },
                        );
                      },
                      decoration: InputDecoration(
                        hintText: _t('find_restaurant_hint'),
                        hintStyle: const TextStyle(
                          color: Color(0xFFA9A9A9),
                          fontSize: 14.5,
                        ),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  hasSearchQuery
                      ? GestureDetector(
                          onTap: () {
                            _searchDebounce?.cancel();
                            _searchController.clear();
                            _searchQuery = '';
                            _applyFilters();
                          },
                          child: const Icon(
                            Icons.clear,
                            color: Colors.grey,
                            size: 20,
                          ),
                        )
                      : const Icon(
                          Icons.search,
                          color: Color(0xFF9CA3AF),
                          size: 20,
                        ),
                ],
              ),
            ),
          ),

          // 📋 4. 搜尋結果浮動列表
          if (hasSearchQuery)
            Positioned(
              top: topPadding + 100,
              left: 16,
              right: 16,
              child: Container(
                constraints: const BoxConstraints(maxHeight: 240),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.96),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFE5E7EB),
                    width: 0.8,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha((0.1 * 255).round()),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: _filteredRestaurants.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Text(
                          _t('no_restaurant_found'),
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 14,
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        itemCount: _filteredRestaurants.length,
                        separatorBuilder: (context, index) => const Divider(
                          height: 1,
                          color: Color(0xFFF3F4F6),
                        ),
                        itemBuilder: (context, index) {
                          final shop = _filteredRestaurants[index];
                          final bool isOpen = shop.isOpen;
                          return Material(
                            color: Colors.transparent,
                            child: ListTile(
                              dense: true,
                              leading: Text(
                                shop.flag,
                                style: const TextStyle(fontSize: 18),
                              ),
                              title: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      shop.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                        color: Color(0xFF1F2937),
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isOpen
                                          ? const Color(0xFFECFDF5)
                                          : const Color(0xFFF3F4F6),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      isOpen
                                          ? _t('open_now')
                                          : _t('closed_now'),
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: isOpen
                                            ? const Color(0xFF059669)
                                            : const Color(0xFF6B7280),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              subtitle: Text(
                                shop.address,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey,
                                ),
                              ),
                              onTap: () {
                                _searchDebounce?.cancel();
                                FocusScope.of(context).unfocus();
                                _searchQuery = '';
                                _searchController.text = shop.name;
                                _applyFilters();
                                _onMarkerTapped(shop);
                              },
                            ),
                          );
                        },
                      ),
              ),
            ),

          // 🟣 5. 頂部雙篩選列
          if (!hasSearchQuery)
            Positioned(
              top: topPadding + 104,
              left: 16,
              right: 16,
              child: Row(
                children: [
                  Flexible(
                    flex: 1,
                    child: GestureDetector(
                      onTap: () =>
                          setState(() => _isFilterOpen = !_isFilterOpen),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF5F33E1),
                          borderRadius: BorderRadius.circular(15),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black
                                  .withAlpha((0.12 * 255).round()),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 20,
                              height: 20,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                _countryList
                                    .firstWhere(
                                      (c) => c.code == _selectedCountryFilter,
                                      orElse: () => _countryList.first,
                                    )
                                    .flag,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                _t('country_filter'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w500,
                                  fontSize: 13,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              _isFilterOpen
                                  ? Icons.arrow_drop_up
                                  : Icons.arrow_drop_down,
                              color: Colors.white,
                              size: 18,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 1,
                    child: GestureDetector(
                      onTap: () {
                        _onlyShowOpen = !_onlyShowOpen;
                        _applyFilters();
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: _onlyShowOpen
                              ? const Color(0xFF10B981)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(
                            color: _onlyShowOpen
                                ? const Color(0xFF059669)
                                : const Color(0xFFE5E7EB),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black
                                  .withAlpha((0.08 * 255).round()),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _onlyShowOpen
                                  ? Icons.check_circle_rounded
                                  : Icons.access_time_filled_rounded,
                              color: _onlyShowOpen
                                  ? Colors.white
                                  : const Color(0xFF10B981),
                              size: 15,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                _t('filter_open_only'),
                                style: TextStyle(
                                  color: _onlyShowOpen
                                      ? Colors.white
                                      : const Color(0xFF374151),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // 📋 6. 展開的國家下拉選單
          if (_isFilterOpen && !hasSearchQuery)
            Positioned(
              top: topPadding + 150,
              left: 16,
              child: Container(
                width: 154,
                height: 268,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFF3F4F6),
                    width: 0.8,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha((0.12 * 255).round()),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  itemCount: _countryList.length,
                  itemBuilder: (context, index) {
                    final item = _countryList[index];
                    final isSelected = _selectedCountryFilter == item.code;
                    return Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () {
                          _selectedCountryFilter = item.code;
                          _isFilterOpen = false;
                          _applyFilters();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          color: isSelected
                              ? const Color(0xFFF3F4F6)
                              : Colors.transparent,
                          child: Row(
                            children: [
                              Text(
                                item.flag,
                                style: const TextStyle(fontSize: 14),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  item.name,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    color: const Color(0xFF1F2937),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),

          // 🏪 7. 店家詳細資訊彈出卡片（局部監聽鍵盤高度）
          if (_selectedRestaurant != null)
            Positioned(
              bottom: 45,
              left: 16,
              right: 16,
              child: Builder(
                builder: (context) {
                  if (MediaQuery.viewInsetsOf(context).bottom > 0) {
                    return const SizedBox.shrink();
                  }
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withAlpha((0.15 * 255).round()),
                          blurRadius: 15,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Text(
                              _selectedRestaurant!.flag,
                              style: const TextStyle(fontSize: 22),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _selectedRestaurant!.name,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1F2937),
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Builder(
                              builder: (context) {
                                final bool isOpen = isRestaurantOpenNow(
                                  _selectedRestaurant!.operatingHours,
                                );
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isOpen
                                        ? const Color(0xFFECFDF5)
                                        : const Color(0xFFF3F4F6),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: isOpen
                                          ? const Color(0xFFA7F3D0)
                                          : const Color(0xFFE5E7EB),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 6,
                                        height: 6,
                                        decoration: BoxDecoration(
                                          color: isOpen
                                              ? const Color(0xFF10B981)
                                              : const Color(0xFF9CA3AF),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        isOpen
                                            ? _t('open_now')
                                            : _t('closed_now'),
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: isOpen
                                              ? const Color(0xFF047857)
                                              : const Color(0xFF6B7280),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              icon: const Icon(
                                Icons.close,
                                color: Colors.grey,
                                size: 20,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: () {
                                setState(() => _selectedRestaurant = null);
                                _rebuildMarkersOnly();
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF9FAFB),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFF3F4F6)),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.access_time_rounded,
                                size: 15,
                                color: Color(0xFF6B7280),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '${_t('operating_hours_title')}: ',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF4B5563),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  getTodayHoursDisplay(
                                    _selectedRestaurant!.operatingHours,
                                  ),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Color(0xFF1F2937),
                                    fontWeight: FontWeight.w500,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '📍 ${_t('address_label')}: ${_selectedRestaurant!.address}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF6B7280),
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          height: 46,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF5F33E1),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            icon: const Icon(Icons.map_outlined, size: 18),
                            label: Text(
                              _t('google_map_navigate'),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            onPressed: () => _openGoogleMap(
                              _selectedRestaurant!.point.latitude,
                              _selectedRestaurant!.point.longitude,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

          // 🧭 8. 定位羅盤按鈕（局部監聽鍵盤高度）
          if (_selectedRestaurant == null && !hasSearchQuery)
            Positioned(
              bottom: 50,
              right: 16,
              child: Builder(
                builder: (context) {
                  if (MediaQuery.viewInsetsOf(context).bottom > 0) {
                    return const SizedBox.shrink();
                  }
                  return FloatingActionButton(
                    mini: true,
                    backgroundColor: _isTrackingUser
                        ? const Color(0xFF5F33E1)
                        : const Color(0xFF8EA0D4),
                    shape: const CircleBorder(),
                    onPressed: () => _locateUser(moveToPosition: true),
                    child: const Icon(
                      Icons.explore_outlined,
                      color: Colors.white,
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}