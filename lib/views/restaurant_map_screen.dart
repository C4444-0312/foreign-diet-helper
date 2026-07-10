import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart'; // 💡 終極修正：套件叫 latlong2，但引入路徑是 latlong.dart

class RestaurantMapScreen extends StatefulWidget {
  const RestaurantMapScreen({super.key});

  @override
  State<RestaurantMapScreen> createState() => _RestaurantMapScreenState();
}

class _RestaurantMapScreenState extends State<RestaurantMapScreen> {
  final MapController _mapController = MapController();
  String _selectedRestaurantName = '';
  String _selectedRestaurantDesc = '';
  bool _showPopup = false;

  // 💡 模擬台灣（台北）專屬的外籍友善、過敏原安全餐廳數據
  final List<Map<String, dynamic>> _safeSpots = [
    {
      'name': 'Din Tai Fung (Taipei 101)',
      'desc': 'Clear allergen labeling available. Safe for peanut allergies.',
      'lat': 25.0334,
      'lng': 121.5642,
      'color': Colors.green,
    },
    {
      'name': 'Mala Hotpot (Ximen)',
      'desc': 'Warning: Uses peanut sauce in dipping area. Cross-contamination risk!',
      'lat': 25.0435,
      'lng': 121.5074,
      'color': Colors.red,
    },
    {
      'name': 'Shilin Night Market Safe Zone',
      'desc': 'Verified soy milk vendor with English menu.',
      'lat': 25.0878,
      'lng': 121.5242,
      'color': const Color(0xFF5F33E1),
    }
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 24.0, right: 24.0, top: 16.0, bottom: 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 頂部大標題
          const Text(
            'Restaurant Map',
            style: TextStyle(
              fontFamily: 'Lexend Deca',
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: Color(0xFF24252C),
            ),
          ),
          const SizedBox(height: 8),
          
          // 副標題說明文字
          const Text(
            'Explore safe restaurants flagged near you based on your dietary profile.',
            style: TextStyle(
              fontFamily: 'Lexend Deca',
              fontSize: 14,
              color: Color(0xFF6E6A7C),
            ),
          ),
          const SizedBox(height: 20),
          
          // 核心地圖區域
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 15,
                    offset: const Offset(0, 5),
                  )
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Stack(
                  children: [
                    // 🗺️ Leaflet OpenStreetMap 實裝核心
                    FlutterMap(
                      mapController: _mapController,
                      options: const MapOptions(
                        initialCenter: LatLng(25.0462, 121.5175), // 預設聚焦台灣台北車站核心區
                        initialZoom: 13.0, // 適合看清街道與標記的縮放層級
                        maxZoom: 18.0,
                        minZoom: 3.0,
                      ),
                      children: [
                        // A. 載入 OpenStreetMap 免費圖資層
                        TileLayer(
                          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.example.smart_dining_assistant',
                        ),
                        
                        // B. 渲染安全餐廳大頭針大軍 (MarkerLayer)
                        MarkerLayer(
                          markers: _safeSpots.map((spot) {
                            return Marker(
                              point: LatLng(spot['lat'], spot['lng']),
                              width: 40,
                              height: 40,
                              alignment: Alignment.topCenter,
                              child: GestureDetector(
                                onTap: () {
                                  setState(() {
                                    _selectedRestaurantName = spot['name'];
                                    _selectedRestaurantDesc = spot['desc'];
                                    _showPopup = true;
                                  });
                                  // 同步將視角平滑移動到點擊的標記點
                                  _mapController.move(LatLng(spot['lat'], spot['lng']), 14.5);
                                },
                                child: Icon(
                                  Icons.location_on_rounded,
                                  color: spot['color'],
                                  size: 38,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),

                    // 🔍 浮動頂部地圖搜尋列
                    Positioned(
                      top: 16,
                      left: 16,
                      right: 16,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 10,
                              offset: const Offset(0, 2),
                            )
                          ],
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.search_rounded, color: Colors.grey),
                            SizedBox(width: 12),
                            Text(
                              'Search safe food spots in Taiwan...',
                              style: TextStyle(
                                fontFamily: 'Lexend Deca',
                                color: Colors.grey,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // 🏪 點擊大頭針彈出的精緻餐廳詳情資訊卡 (Popup Card)
                    if (_showPopup)
                      Positioned(
                        bottom: 20,
                        left: 16,
                        right: 16,
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.12),
                                blurRadius: 20,
                                offset: const Offset(0, 4),
                              )
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      _selectedRestaurantName,
                                      style: const TextStyle(
                                        fontFamily: 'Lexend Deca',
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                        color: Color(0xFF24252C),
                                      ),
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: () => setState(() => _showPopup = false),
                                    child: const Icon(Icons.close_rounded, color: Colors.grey, size: 20),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _selectedRestaurantDesc,
                                style: const TextStyle(
                                  fontFamily: 'Lexend Deca',
                                  fontSize: 13,
                                  color: Color(0xFF6E6A7C),
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}