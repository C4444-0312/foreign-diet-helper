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

  // 核心快取資料結構
  List<Map<String, dynamic>> _allRestaurants = [];
  List<Map<String, dynamic>> _filteredRestaurants = [];
  List<Marker> _mapMarkers = [];
  bool _isLoading = true;

  // 篩選與搜尋文字狀態
  String _selectedCountryFilter = 'All';
  bool _isFilterOpen = false;
  String _searchQuery = '';

  // 當前被點擊的店家詳細資訊
  Map<String, dynamic>? _selectedRestaurant;

  // 多國語系對照變數
  String _currentLanguage = 'English';
  Map<String, dynamic> _localizedStrings = {};

  // 定位與方向追蹤變數
  StreamSubscription<Position>? _positionStreamSubscription;
  LatLng? _currentPosition;
  double _currentHeading = 0.0;
  bool _isTrackingUser = false;

  // 國家清單對照表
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
      final String jsonContent = await DefaultAssetBundle.of(
        context,
      ).loadString('assets/lang/translations.json');
      final Map<String, dynamic> totalMap = json.decode(jsonContent);
      if (totalMap.containsKey(_currentLanguage)) {
        setState(() {
          _localizedStrings = totalMap[_currentLanguage];
        });
      }
    } catch (e) {
      debugPrint("❌ 載入地圖語系失敗: $e");
    }
  }

  String _t(String key) {
    return _localizedStrings[key] ?? key;
  }

  Future<void> _fetchRestaurantsData() async {
    try {
      final snapshot = await _firestore.collection('restaurant').get();
      final List<Map<String, dynamic>> tempList = [];

      for (var doc in snapshot.docs) {
        final data = doc.data();
        final GeoPoint? geoPoint = data['location'] as GeoPoint?;
        if (geoPoint == null) continue;

        tempList.add({
          'id': doc.id,
          'name': data['name'] ?? '',
          'country_code': data['country_code'] ?? 'All',
          'address': data['address'] ?? '未提供地址',
          'lat': geoPoint.latitude,
          'lng': geoPoint.longitude,
        });
      }

      _allRestaurants = tempList;
      _updateFilterAndMarkers();
    } catch (e) {
      setState(() => _isLoading = false);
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
      return matchesCountry && matchesSearch;
    }).toList();

    final List<Marker> tempMarkers = [];

    // 1. 若有使用者即時定位，加上使用者定位 Marker (設定 rotate: true 保持正立)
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

    // 2. 加入所有餐廳地圖標記 (設定 rotate: true 確保旋轉地圖時國旗保持正立)
    for (var shop in tempList) {
      final bool isSelected =
          _selectedRestaurant != null &&
          _selectedRestaurant!['id'] == shop['id'];

      tempMarkers.add(
        Marker(
          point: LatLng(shop['lat'], shop['lng']),
          width: 45,
          height: 44,
          alignment: Alignment.center,
          rotate: true,
          child: GestureDetector(
            onTap: () => _onMarkerTapped(shop),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutBack,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: isSelected ? const Color(0xFFEBE5FF) : Colors.white,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected
                      ? const Color(0xFF5F33E1)
                      : const Color(0xFFD1D5DB),
                  width: isSelected ? 2.8 : 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isSelected
                        ? const Color(0xFF5F33E1).withValues(alpha: 0.45)
                        : Colors.black.withAlpha((0.15 * 255).round()),
                    blurRadius: isSelected ? 12 : 4,
                    spreadRadius: isSelected ? 2 : 0,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  getFlagEmoji(shop['country_code']),
                  style: const TextStyle(fontSize: 18),
                ),
              ),
            ),
          ),
        ),
      );
    }

    setState(() {
      _filteredRestaurants = tempList;
      _mapMarkers = tempMarkers;
      _isLoading = false;
    });
  }

  // 地圖移動動畫潤滑控制函式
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
    _animatedMapMove(LatLng(shop['lat'], shop['lng']), 16.0);
  }

  // 獲取手機 GPS 位置並支援自動追蹤與旋轉方向
  Future<void> _locateUser({bool moveToPosition = true}) async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (moveToPosition) _showSnackBar('請開啟手機的 GPS 定位服務喔！');
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        if (moveToPosition) _showSnackBar('定位權限被拒絕了，無法獲取目前位置。');
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      if (moveToPosition) _showSnackBar('定位權限被永久拒絕，請至手機設定中開啟。');
      return;
    }

    try {
      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      final LatLng userLatLng = LatLng(position.latitude, position.longitude);

      setState(() {
        _currentPosition = userLatLng;
        _currentHeading = position.heading;
      });

      if (moveToPosition) {
        _isTrackingUser = true;
        _selectedRestaurant = null;
        _mapController.moveAndRotate(userLatLng, 16.0, _currentHeading);
        _startLocationUpdates();
      }

      _updateFilterAndMarkers();
    } catch (e) {
      if (moveToPosition) _showSnackBar('獲取位置時發生錯誤: $e');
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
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
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('無法開啟地圖: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;

    return Container(
      color: Colors.white,
      child: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF5F33E1)),
            )
          : Stack(
              children: [
                // 🗺️ 1. 底層地圖
                Positioned.fill(
                  child: MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(viewInsets: EdgeInsets.zero),
                    child: FlutterMap(
                      mapController: _mapController,
                      options: MapOptions(
                        initialCenter: const LatLng(22.9110, 120.2700),
                        initialZoom: 14.0,
                        minZoom: 7.5,
                        maxZoom: 18.0,
                        interactionOptions: const InteractionOptions(
                          flags: InteractiveFlag.all,
                        ),
                        onPositionChanged: (position, hasGesture) {
                          if (hasGesture && _isTrackingUser) {
                            setState(() {
                              _isTrackingUser = false;
                            });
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

                // 🔍 2. 頂部店家名稱搜尋列
                Positioned(
                  top: 50,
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

                // 📋 3. 搜尋結果浮動列表
                if (_searchQuery.isNotEmpty)
                  Positioned(
                    top: 102,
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
                                return Material(
                                  color: Colors.transparent,
                                  child: ListTile(
                                    dense: true,
                                    leading: Text(
                                      getFlagEmoji(shop['country_code']),
                                      style: const TextStyle(fontSize: 18),
                                    ),
                                    title: Text(
                                      shop['name'],
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                        color: Color(0xFF1F2937),
                                      ),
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

                // 🟣 4. 國家篩選按鈕 (Country Filter)
                if (_searchQuery.isEmpty)
                  Positioned(
                    top: 110,
                    left: 16,
                    child: GestureDetector(
                      onTap: () =>
                          setState(() => _isFilterOpen = !_isFilterOpen),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF5F33E1),
                          borderRadius: BorderRadius.circular(15),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withAlpha(
                                (0.12 * 255).round(),
                              ),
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
                            const SizedBox(width: 8),
                            Text(
                              _t('country_filter'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w500,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(width: 6),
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

                // 📋 5. 展開的國家下拉選單
                if (_isFilterOpen && _searchQuery.isEmpty)
                  Positioned(
                    top: 155,
                    left: 27,
                    child: Container(
                      width: 144,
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

                // 🏪 6. 店家詳細資訊彈出卡片 (Popup Card)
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
                                getFlagEmoji(
                                  _selectedRestaurant!['country_code'],
                                ),
                                style: const TextStyle(fontSize: 20),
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
                                ),
                              ),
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
                          const SizedBox(height: 8),
                          Text(
                            '📍 ${_t('address_label')}: ${_selectedRestaurant!['address']}',
                            style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF6B7280),
                            ),
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            height: 50,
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

                // 🧭 7. 定位羅盤按鈕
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
