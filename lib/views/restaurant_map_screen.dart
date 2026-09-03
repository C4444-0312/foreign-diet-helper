import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  // 快取資料結構
  List<Map<String, dynamic>> _allRestaurants = [];
  List<Map<String, dynamic>> _filteredRestaurants = [];
  List<Marker> _mapMarkers = [];
  bool _isLoading = true;
  bool _isLocating = false;

  // 當前縮放層級追蹤
  double _currentZoom = 14.0;

  // 篩選狀態
  String _selectedCountryFilter = 'All';
  bool _isFilterOpen = false;
  bool _onlyShowOpen = false;
  String _searchQuery = '';

  // 點擊店家
  Map<String, dynamic>? _selectedRestaurant;

  // 多國語系
  String _currentLanguage = 'English';
  Map<String, dynamic> _localizedStrings = {};

  // 定位串流
  StreamSubscription<Position>? _positionStreamSubscription;
  LatLng? _currentPosition;
  double _currentHeading = 0.0;
  bool _isTrackingUser = false;

  final List<Map<String, String>> _countryList = [
    {'code': 'All', 'name': 'All', 'flag': '🌐'},
    {'code': 'JP', 'name': 'Japanese', 'flag': '🇯🇵'},
    {'code': 'KR', 'name': 'Korean', 'flag': '🇰🇷'},
    {'code': 'IN', 'name': 'India', 'flag': '🇮🇳'},
    {'code': 'PH', 'name': 'Filipino', 'flag': '🇵🇭'},
    {'code': 'MY', 'name': 'Malaysian', 'flag': '🇲🇾'},
    {'code': 'TH', 'name': 'Thai', 'flag': '🇹🇭'},
    {'code': 'VN', 'name': 'Vietnamese', 'flag': '🇻🇳'},
    {'code': 'ID', 'name': 'Indonesian', 'flag': '🇮🇩'},
  ];

  static const List<String> _weekdays = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'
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
    _positionStreamSubscription?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadTranslations() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _currentLanguage = prefs.getString('user_language') ?? 'English';
      final String jsonContent = await DefaultAssetBundle.of(context)
          .loadString('assets/lang/translations.json');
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
  bool isRestaurantOpenNow(Map<String, dynamic>? operatingHours, {DateTime? customNow}) {
    if (operatingHours == null || operatingHours.isEmpty) return false;

    final now = customNow ?? DateTime.now();
    final int todayWeekdayIdx = now.weekday;
    final int yesterdayWeekdayIdx = (todayWeekdayIdx == 1) ? 7 : todayWeekdayIdx - 1;

    final String todayKey = _weekdays[todayWeekdayIdx - 1];
    final String yesterdayKey = _weekdays[yesterdayWeekdayIdx - 1];
    final int currentMinutes = now.hour * 60 + now.minute;

    final List<dynamic> todayPeriods = operatingHours[todayKey] ?? [];
    for (var period in todayPeriods) {
      final String p = period.toString().trim();
      if (p == '24 小時營業' || p == '24小時營業' || p.toLowerCase().contains('24 hour')) {
        return true;
      }
      if (p == '休息' || p.isEmpty) continue;

      final clean = p.replaceAll('~', '-').replaceAll('–', '-').replaceAll('—', '-');
      if (clean.contains('-')) {
        final parts = clean.split('-');
        if (parts.length == 2) {
          try {
            final s = parts[0].trim().split(':');
            final e = parts[1].trim().split(':');
            final startMins = int.parse(s[0]) * 60 + int.parse(s[1]);
            final endMins = int.parse(e[0]) * 60 + int.parse(e[1]);

            if (startMins <= endMins) {
              if (currentMinutes >= startMins && currentMinutes < endMins) return true;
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
      final clean = p.replaceAll('~', '-').replaceAll('–', '-').replaceAll('—', '-');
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

  String getTodayHoursDisplay(Map<String, dynamic>? operatingHours) {
    if (operatingHours == null || operatingHours.isEmpty) return _t('closed_day');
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
      final List<Map<String, dynamic>> tempList = [];

      for (var doc in snapshot.docs) {
        final data = doc.data();
        final GeoPoint? geoPoint = data['location'] as GeoPoint?;
        if (geoPoint == null) continue;

        final opHours = data['operating_hours'] as Map<String, dynamic>?;

        tempList.add({
          'id': doc.id,
          'name': data['name'] ?? '',
          'country_code': data['country_code'] ?? 'All',
          'address': data['address'] ?? '未提供地址',
          'lat': geoPoint.latitude,
          'lng': geoPoint.longitude,
          'operating_hours': opHours ?? {},
        });
      }

      if (!mounted) return;
      _allRestaurants = tempList;
      _updateFilterAndMarkers();
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
      debugPrint("Firebase 讀取錯誤: $e");
    }
  }

  void _updateFilterAndMarkers() {
    final List<Map<String, dynamic>> tempList = _allRestaurants.where((shop) {
      final bool matchesCountry =
          _selectedCountryFilter == 'All' ||
          shop['country_code'] == _selectedCountryFilter;
      final bool matchesSearch =
          _searchQuery.isEmpty ||
          shop['name'].toLowerCase().contains(_searchQuery.toLowerCase());

      final bool isOpen = isRestaurantOpenNow(shop['operating_hours']);
      final bool matchesOpen = !_onlyShowOpen || isOpen;

      return matchesCountry && matchesSearch && matchesOpen;
    }).toList();

    // 🌟 依 Zoom 比例計算標記尺寸 (最小 25px、最大 46px)
    final double markerSize = (_currentZoom >= 14.0)
        ? 46.0
        : (_currentZoom <= 10.0)
            ? 25.0
            : 25.0 + ((_currentZoom - 10.0) / 4.0) * 21.0;

    // 依尺寸調整國旗字體 (最小 12px、最大 20px)
    final double flagFontSize = (_currentZoom >= 14.0)
        ? 20.0
        : (_currentZoom <= 10.0)
            ? 12.0
            : 12.0 + ((_currentZoom - 10.0) / 4.0) * 8.0;

    // 縮小至 11.5 以下時隱藏右上角狀態綠點以保畫面清爽
    final bool showStatusDot = _currentZoom >= 11.5;

    final List<Marker> tempMarkers = [];

    // 1. 使用者定位點
    if (_currentPosition != null) {
      tempMarkers.add(
        Marker(
          point: _currentPosition!,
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
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // 2. 餐廳地標 Marker (自適應縮放尺寸)
    for (var shop in tempList) {
      final bool isSelected =
          _selectedRestaurant != null &&
          _selectedRestaurant!['id'] == shop['id'];
      
      final bool isOpen = isRestaurantOpenNow(shop['operating_hours']);

      final double actualSize = isSelected ? (markerSize + 4).clamp(30.0, 52.0) : markerSize;

      tempMarkers.add(
        Marker(
          point: LatLng(shop['lat'], shop['lng']),
          width: actualSize,
          height: actualSize,
          alignment: Alignment.center,
          rotate: true,
          child: GestureDetector(
            onTap: () => _onMarkerTapped(shop),
            child: Container(
              width: actualSize,
              height: actualSize,
              decoration: BoxDecoration(
                color: isSelected 
                    ? const Color(0xFFEBE5FF) 
                    : (isOpen ? Colors.white : const Color(0xFFF3F4F6).withValues(alpha: 0.85)),
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected
                      ? const Color(0xFF5F33E1)
                      : (isOpen ? const Color(0xFF10B981) : const Color(0xFFD1D5DB)),
                  width: isSelected ? 2.5 : (_currentZoom < 11.0 ? 1.0 : 1.4),
                ),
                boxShadow: [
                  BoxShadow(
                    color: isSelected
                        ? const Color(0xFF5F33E1).withValues(alpha: 0.45)
                        : (isOpen ? Colors.black26 : Colors.black12),
                    blurRadius: isSelected ? 8 : 3,
                    spreadRadius: isSelected ? 1 : 0,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Opacity(
                    opacity: isOpen ? 1.0 : 0.35,
                    child: Text(
                      getFlagEmoji(shop['country_code']),
                      style: TextStyle(fontSize: flagFontSize),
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
                          color: isOpen ? const Color(0xFF10B981) : const Color(0xFF9CA3AF),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.0),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (!mounted) return;
    setState(() {
      _filteredRestaurants = tempList;
      _mapMarkers = tempMarkers;
      _isLoading = false;
    });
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
      duration: const Duration(milliseconds: 600),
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
      }
    });

    controller.forward();
  }

  void _onMarkerTapped(Map<String, dynamic> shop) {
    _isTrackingUser = false;
    setState(() {
      _selectedRestaurant = shop;
    });
    _updateFilterAndMarkers();
    _animatedMapMove(LatLng(shop['lat'], shop['lng']), 16.5);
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
      if (moveToPosition) _showSnackBar(_t('location_permission_permanently_denied'));
      return;
    }

    if (moveToPosition) {
      setState(() => _isLocating = true);
    }

    try {
      Position? lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null && mounted) {
        final LatLng quickPos = LatLng(lastKnown.latitude, lastKnown.longitude);
        _currentPosition = quickPos;
        if (moveToPosition) {
          _animatedMapMove(quickPos, 16.0);
        }
        _updateFilterAndMarkers();
      }

      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 5),
        ),
      );

      if (!mounted) return;
      final LatLng userLatLng = LatLng(position.latitude, position.longitude);

      setState(() {
        _currentPosition = userLatLng;
        _currentHeading = position.heading;
        _isLocating = false;
      });

      if (moveToPosition) {
        _isTrackingUser = true;
        _selectedRestaurant = null;
        _animatedMapMove(userLatLng, 16.5);
        _startLocationUpdates();
      }

      _updateFilterAndMarkers();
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
            setState(() {
              _currentPosition = newPos;
              _currentHeading = position.heading;
            });
            _updateFilterAndMarkers();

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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('無法開啟地圖: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;

    return Container(
      color: Colors.white,
      child: Stack(
        children: [
          // 🗺️ 1. 底層地圖
          Positioned.fill(
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(viewInsets: EdgeInsets.zero),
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
                  onPositionChanged: (position, hasGesture) {
                    if (hasGesture && _isTrackingUser) {
                      _isTrackingUser = false;
                    }
                    // 🌟 縮放層級變更超過門檻 (0.35) 時重新計算標記尺寸，減少過度渲染
                    final newZoom = position.zoom;
                    if ((newZoom - _currentZoom).abs() > 0.35) {
                      _currentZoom = newZoom;
                      _updateFilterAndMarkers();
                    }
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
                        'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png',
                    subdomains: const ['a', 'b', 'c', 'd'],
                    keepBuffer: 6,
                    tileUpdateTransformer:
                        TileUpdateTransformers.debounce(
                          const Duration(milliseconds: 100),
                        ),
                  ),
                  MarkerLayer(markers: _mapMarkers),
                ],
              ),
            ),
          ),

          // 🏷️ 頂部「餐廳地圖」標題列
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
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
                    Shadow(
                      color: Colors.white,
                      blurRadius: 8,
                    ),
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
                        BoxShadow(color: Colors.black12, blurRadius: 10)
                      ],
                    ),
                    child: const CircularProgressIndicator(color: Color(0xFF5F33E1)),
                  ),
                ),
              ),
            ),

          // 🔍 3. 頂部店家搜尋列
          Positioned(
            top: MediaQuery.of(context).padding.top + 52,
            left: 16,
            right: 16,
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFFE5E7EB),
                  width: 0.8,
                ),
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
                      controller: _searchController,
                      onChanged: (value) {
                        _searchQuery = value;
                        _updateFilterAndMarkers();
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
                  _searchQuery.isNotEmpty
                      ? GestureDetector(
                          onTap: () {
                            _searchController.clear();
                            _searchQuery = '';
                            _updateFilterAndMarkers();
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
          if (_searchQuery.isNotEmpty)
            Positioned(
              top: MediaQuery.of(context).padding.top + 100,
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
                        separatorBuilder: (context, index) =>
                            const Divider(
                              height: 1,
                              color: Color(0xFFF3F4F6),
                            ),
                        itemBuilder: (context, index) {
                          final shop = _filteredRestaurants[index];
                          final bool isOpen = isRestaurantOpenNow(shop['operating_hours']);
                          return Material(
                            color: Colors.transparent,
                            child: ListTile(
                              dense: true,
                              leading: Text(
                                getFlagEmoji(shop['country_code']),
                                style: const TextStyle(fontSize: 18),
                              ),
                              title: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      shop['name'],
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                        color: Color(0xFF1F2937),
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: isOpen ? const Color(0xFFECFDF5) : const Color(0xFFF3F4F6),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      isOpen ? _t('open_now') : _t('closed_now'),
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: isOpen ? const Color(0xFF059669) : const Color(0xFF6B7280),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              subtitle: Text(
                                shop['address'],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey,
                                ),
                              ),
                              onTap: () {
                                FocusScope.of(context).unfocus();
                                _searchQuery = '';
                                _searchController.text = shop['name'];
                                _onMarkerTapped(shop);
                              },
                            ),
                          );
                        },
                      ),
              ),
            ),

          // 🟣 5. 頂部雙篩選列
          if (_searchQuery.isEmpty)
            Positioned(
              top: MediaQuery.of(context).padding.top + 104,
              left: 16,
              right: 16,
              child: Row(
                children: [
                  Flexible(
                    flex: 1,
                    child: GestureDetector(
                      onTap: () => setState(() => _isFilterOpen = !_isFilterOpen),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF5F33E1),
                          borderRadius: BorderRadius.circular(15),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withAlpha((0.12 * 255).round()),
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
                                _countryList.firstWhere(
                                  (c) => c['code'] == _selectedCountryFilter,
                                )['flag']!,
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
                              _isFilterOpen ? Icons.arrow_drop_up : Icons.arrow_drop_down,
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
                        setState(() {
                          _onlyShowOpen = !_onlyShowOpen;
                        });
                        _updateFilterAndMarkers();
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: _onlyShowOpen ? const Color(0xFF10B981) : Colors.white,
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(
                            color: _onlyShowOpen ? const Color(0xFF059669) : const Color(0xFFE5E7EB),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withAlpha((0.08 * 255).round()),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _onlyShowOpen ? Icons.check_circle_rounded : Icons.access_time_filled_rounded,
                              color: _onlyShowOpen ? Colors.white : const Color(0xFF10B981),
                              size: 15,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                _t('filter_open_only'),
                                style: TextStyle(
                                  color: _onlyShowOpen ? Colors.white : const Color(0xFF374151),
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
          if (_isFilterOpen && _searchQuery.isEmpty)
            Positioned(
              top: MediaQuery.of(context).padding.top + 150,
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
                    final isSelected =
                        _selectedCountryFilter == item['code'];
                    return Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () {
                          _selectedCountryFilter = item['code']!;
                          _isFilterOpen = false;
                          _updateFilterAndMarkers();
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
                                item['flag']!,
                                style: const TextStyle(fontSize: 14),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  item['name']!,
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

          // 🏪 7. 店家詳細資訊彈出卡片
          if (_selectedRestaurant != null && !isKeyboardOpen)
            Positioned(
              bottom: 45,
              left: 16,
              right: 16,
              child: Container(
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
                          getFlagEmoji(_selectedRestaurant!['country_code']),
                          style: const TextStyle(fontSize: 22),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _selectedRestaurant!['name'],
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
                            final bool isOpen = isRestaurantOpenNow(_selectedRestaurant!['operating_hours']);
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: isOpen ? const Color(0xFFECFDF5) : const Color(0xFFF3F4F6),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: isOpen ? const Color(0xFFA7F3D0) : const Color(0xFFE5E7EB),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: isOpen ? const Color(0xFF10B981) : const Color(0xFF9CA3AF),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    isOpen ? _t('open_now') : _t('closed_now'),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: isOpen ? const Color(0xFF047857) : const Color(0xFF6B7280),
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
                            _updateFilterAndMarkers();
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF9FAFB),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFF3F4F6)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.access_time_rounded, size: 15, color: Color(0xFF6B7280)),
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
                              getTodayHoursDisplay(_selectedRestaurant!['operating_hours']),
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
                      '📍 ${_t('address_label')}: ${_selectedRestaurant!['address']}',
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
                          _selectedRestaurant!['lat'],
                          _selectedRestaurant!['lng'],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // 🧭 8. 定位羅盤按鈕
          if (_selectedRestaurant == null &&
              _searchQuery.isEmpty &&
              !isKeyboardOpen)
            Positioned(
              bottom: 50,
              right: 16,
              child: FloatingActionButton(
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
              ),
            ),
        ],
      ),
    );
  }
}