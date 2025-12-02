import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';

// Activity Model
class Activity {
  final String? id;
  final double latitude;
  final double longitude;
  final String imagePath;
  final DateTime timestamp;
  final String? remoteImageUrl;

  Activity({
    this.id,
    required this.latitude,
    required this.longitude,
    required this.imagePath,
    required this.timestamp,
    this.remoteImageUrl,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'latitude': latitude,
      'longitude': longitude,
      'imagePath': imagePath,
      'timestamp': timestamp.toIso8601String(),
      'remoteImageUrl': remoteImageUrl,
    };
  }

  static Activity fromJson(Map<String, dynamic> json) {
    return Activity(
      id: json['id'],
      latitude: json['latitude'],
      longitude: json['longitude'],
      imagePath: json['imagePath'] ?? '',
      timestamp: DateTime.parse(json['timestamp']),
      remoteImageUrl: json['remoteImageUrl'],
    );
  }
}

// API Service
class ApiService {
  static const String baseUrl = 'http://localhost:3000/api';
  final _client = http.Client();

  Future<List<Activity>> fetchActivities() async {
    try {
      final response = await _client.get(
        Uri.parse('$baseUrl/activities'),
        headers: {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data.map<Activity>((json) => Activity.fromJson(json)).toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  Future<bool> postActivity(Activity activity) async {
    try {
      final response = await _client.post(
        Uri.parse('$baseUrl/activities'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(activity.toJson()),
      ).timeout(const Duration(seconds: 10));

      return response.statusCode == 201;
    } catch (e) {
      return false;
    }
  }

  Future<bool> deleteActivity(String id) async {
    try {
      final response = await _client.delete(
        Uri.parse('$baseUrl/activities/$id'),
      ).timeout(const Duration(seconds: 10));

      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  void dispose() => _client.close();
}

// Local Storage Service
class LocalStorageService {
  static const String activitiesKey = 'recent_activities';

  Future<List<Activity>> getRecentActivities() async {
    final prefs = await SharedPreferences.getInstance();
    final activitiesJson = prefs.getStringList(activitiesKey) ?? [];
    return activitiesJson.map<Activity>((json) {
      return Activity.fromJson(jsonDecode(json));
    }).toList();
  }

  Future<void> saveRecentActivities(List<Activity> activities) async {
    final prefs = await SharedPreferences.getInstance();
    final activitiesJson = activities.take(5).map((activity) {
      return jsonEncode(activity.toJson());
    }).toList();
    await prefs.setStringList(activitiesKey, activitiesJson);
  }

  Future<void> addActivity(Activity activity) async {
    final activities = await getRecentActivities();
    activities.insert(0, activity);
    await saveRecentActivities(activities.take(5).toList());
  }
}

// Location Service
class LocationService {
  Future<bool> _checkPermissions() async {
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      return permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;
    }
    return permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always;
  }

  Future<Position?> getCurrentLocation() async {
    if (!await _checkPermissions()) return null;

    try {
      return await Geolocator.getCurrentPosition(
        // Updated to use LocationSettings
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
        ),
      );
    } catch (e) {
      return null;
    }
  }

  Stream<Position> getLocationStream() {
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 10,
      ),
    );
  }
}

// App State Management
class AppState with ChangeNotifier {
  final ApiService _apiService = ApiService();
  final LocalStorageService _localStorageService = LocalStorageService();
  final LocationService _locationService = LocationService();
  final List<Activity> _activities = [];
  Position? _currentPosition;
  bool _isLoading = false;
  String _searchQuery = '';

  List<Activity> get activities => _searchQuery.isEmpty
      ? _activities
      : _activities.where((activity) {
    final timeString = activity.timestamp.toString().toLowerCase();
    return timeString.contains(_searchQuery.toLowerCase());
  }).toList();

  Position? get currentPosition => _currentPosition;
  bool get isLoading => _isLoading;

  AppState() {
    _initialize();
  }

  Future<void> _initialize() async {
    await loadActivities();
    _locationService.getLocationStream().listen(_handlePositionUpdate);
  }

  void _handlePositionUpdate(Position position) {
    _currentPosition = position;
    notifyListeners();
  }

  Future<void> loadActivities() async {
    _setLoading(true);
    try {
      _activities.clear();
      _activities.addAll(await _apiService.fetchActivities());
      _activities.addAll(await _localStorageService.getRecentActivities());
    } catch (e) {
      debugPrint('Error loading activities: $e');
    }
    _setLoading(false); // Fixed: was true, should be false
  }

  Future<bool> addActivity(Activity activity) async {
    _setLoading(true);
    try {
      await _apiService.postActivity(activity);
      await _localStorageService.addActivity(activity);
      _activities.insert(0, activity);
      return true;
    } catch (e) {
      debugPrint('Error adding activity: $e');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> deleteActivity(Activity activity) async {
    _setLoading(true);
    try {
      if (activity.id != null) {
        await _apiService.deleteActivity(activity.id!);
      }
      _activities.remove(activity);
      await _localStorageService.saveRecentActivities(_activities);
      return true;
    } catch (e) {
      debugPrint('Error deleting activity: $e');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void _setLoading(bool loading) {
    if (_isLoading != loading) {
      _isLoading = loading;
      notifyListeners();
    }
  }

  Future<Position?> getCurrentLocation() async {
    return await _locationService.getCurrentLocation();
  }
}

// Main App
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ChangeNotifierProvider(
      create: (context) => AppState(),
      child: const SmartTrackerApp(),
    ),
  );
}

class SmartTrackerApp extends StatelessWidget {
  const SmartTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SmartTracker',
      theme: ThemeData(
        colorSchemeSeed: Colors.blue,
        useMaterial3: true,
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      home: const HomeScreen(),
    );
  }
}

// Home Screen
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  HomeScreenState createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _refreshAllData(BuildContext context) async {
    final appState = context.read<AppState>();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Refreshing data...')),
    );
    await appState.loadActivities();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        title: const Text('SmartTracker'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => _refreshAllData(context),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.map), text: 'Map'),
            Tab(icon: Icon(Icons.history), text: 'History'),
            Tab(icon: Icon(Icons.camera_alt), text: 'Capture'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          MapScreen(),
          HistoryScreen(),
          CameraScreen(),
        ],
      ),
    );
  }
}

// Map Screen - Updated to use Consumer
class MapScreen extends StatelessWidget {
  const MapScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppState>(
      builder: (context, appState, child) {
        final activities = appState.activities;
        final currentPosition = appState.currentPosition;

        if (currentPosition == null) {
          return const Center(child: CircularProgressIndicator());
        }

        final currentLocation = LatLng(
          currentPosition.latitude,
          currentPosition.longitude,
        );

        return MapContent(
          activities: activities,
          currentLocation: currentLocation,
        );
      },
    );
  }
}

// Map Content Widget
class MapContent extends StatelessWidget {
  final List<Activity> activities;
  final LatLng currentLocation;
  final Distance distanceCalculator = const Distance();

  const MapContent({
    super.key,
    required this.activities,
    required this.currentLocation,
  });

  List<Marker> _createMarkers() {
    final markers = <Marker>[];
    const distanceThreshold = 50; // meters

    // Current location marker
    markers.add(
      Marker(
        point: currentLocation,
        width: 40,
        height: 40,
        child: const Icon(Icons.location_pin, color: Colors.blue, size: 30),
      ),
    );

    // Group close activities
    final groupedActivities = <LatLng, List<Activity>>{};
    for (final activity in activities) {
      final point = LatLng(activity.latitude, activity.longitude);
      var addedToGroup = false;

      for (final groupCenter in groupedActivities.keys) {
        final d = distanceCalculator.distance(groupCenter, point);
        if (d < distanceThreshold) {
          groupedActivities[groupCenter]!.add(activity);
          addedToGroup = true;
          break;
        }
      }

      if (!addedToGroup) {
        groupedActivities[point] = [activity];
      }
    }

    // Group markers
    groupedActivities.forEach((point, grouped) {
      final isSingle = grouped.length == 1;
      markers.add(
        Marker(
          point: point,
          width: isSingle ? 30 : 40,
          height: isSingle ? 30 : 40,
          child: Container(
            decoration: BoxDecoration(
              color: isSingle ? Colors.red : Colors.deepOrange,
              shape: isSingle ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: isSingle ? null : BorderRadius.circular(20),
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Text(
                  isSingle ? '' : grouped.length.toString(),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ),
        ),
      );
    });

    return markers;
  }

  @override
  Widget build(BuildContext context) {
    final markers = _createMarkers();

    return Stack(
      children: [
        FlutterMap(
          options: MapOptions(
            initialCenter: currentLocation,
            initialZoom: 13,
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.all),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
              subdomains: const ['a', 'b', 'c'],
            ),
            MarkerLayer(markers: markers),
          ],
        ),
        Positioned(
          bottom: 20,
          right: 20,
          child: FloatingActionButton(
            onPressed: () async {
              final appState = context.read<AppState>();
              final position = await appState.getCurrentLocation();
              if (position != null) {
                // Note: In a real app, you would center the map here
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Current location: ${position.latitude.toStringAsFixed(4)}, '
                        '${position.longitude.toStringAsFixed(4)}'),
                  ),
                );
              }
            },
            tooltip: 'Center on my location',
            child: const Icon(Icons.my_location),
          ),
        ),
      ],
    );
  }
}

// History Screen
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  HistoryScreenState createState() => HistoryScreenState();
}

class HistoryScreenState extends State<HistoryScreen> {
  final TextEditingController _searchController = TextEditingController();
  DateTime? _selectedDate;

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() => _selectedDate = picked);
      context.read<AppState>().setSearchQuery(
          '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}');
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppState>(
      builder: (context, appState, child) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      decoration: const InputDecoration(
                        hintText: 'Search by date...',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: appState.setSearchQuery,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.calendar_today),
                    onPressed: () => _selectDate(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: appState.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _buildActivityList(appState.activities),
            ),
          ],
        );
      },
    );
  }

  Widget _buildActivityList(List<Activity> activities) {
    if (activities.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.history, size: 60, color: Colors.grey),
            SizedBox(height: 16),
            Text('No activities found'),
          ],
        ),
      );
    }

    return ListView.builder(
      itemCount: activities.length,
      itemBuilder: (context, index) {
        final activity = activities[index];
        return ActivityListItem(activity: activity);
      },
    );
  }
}

// Activity List Item
class ActivityListItem extends StatelessWidget {
  final Activity activity;

  const ActivityListItem({super.key, required this.activity});

  String _formatDateTime(DateTime dt) {
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  void _showDeleteDialog(BuildContext context, Activity activity) {
    showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm Delete'),
        content: const Text('Are you sure you want to delete this activity?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    ).then((confirmed) async {
      if (confirmed == true) {
        final success = await context.read<AppState>().deleteActivity(activity);
        if (context.mounted) {
          if (success) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Activity deleted')),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Failed to delete activity')),
            );
          }
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: ListTile(
        contentPadding: const EdgeInsets.all(12),
        leading: activity.remoteImageUrl != null
            ? ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.network(
            activity.remoteImageUrl!,
            width: 50,
            height: 50,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const Icon(Icons.broken_image),
          ),
        )
            : const Icon(Icons.place, size: 36),
        title: Text('Location: ${activity.latitude.toStringAsFixed(4)}, ${activity.longitude.toStringAsFixed(4)}'),
        subtitle: Text('Time: ${_formatDateTime(activity.timestamp.toLocal())}'),
        trailing: IconButton(
          icon: const Icon(Icons.delete, color: Colors.red),
          onPressed: () => _showDeleteDialog(context, activity),
        ),
        onTap: () => _showActivityDetails(context, activity),
      ),
    );
  }

  void _showActivityDetails(BuildContext context, Activity activity) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Activity Details'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                leading: const Icon(Icons.location_pin),
                title: Text('${activity.latitude.toStringAsFixed(6)}, ${activity.longitude.toStringAsFixed(6)}'),
                subtitle: const Text('Coordinates'),
              ),
              ListTile(
                leading: const Icon(Icons.access_time),
                title: Text(_formatDateTime(activity.timestamp.toLocal())),
                subtitle: const Text('Timestamp'),
              ),
              if (activity.remoteImageUrl != null) ...[
                const SizedBox(height: 16),
                const Text('Image:', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      activity.remoteImageUrl!,
                      height: 200,
                      errorBuilder: (_, __, ___) => const Text('Failed to load image'),
                    ),
                  ),
                ),
              ]
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

// Camera Screen
class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  bool _isCapturing = false;
  String? _lastCapturedImage;

  Future<void> _captureActivity() async {
    final appState = context.read<AppState>();
    setState(() => _isCapturing = true);

    try {
      final position = await appState.getCurrentLocation();

      if (position == null) {
        throw Exception('Could not get location');
      }

      // Simulate image capture
      await Future.delayed(const Duration(milliseconds: 500));
      final imageUrl = 'https://picsum.photos/300/200?${DateTime.now().millisecondsSinceEpoch}';

      final activity = Activity(
        latitude: position.latitude,
        longitude: position.longitude,
        imagePath: 'simulated_capture',
        timestamp: DateTime.now(),
        remoteImageUrl: imageUrl,
      );

      final success = await appState.addActivity(activity);

      if (success && mounted) {
        setState(() => _lastCapturedImage = imageUrl);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Activity captured successfully!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isCapturing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: _captureActivity,
        tooltip: 'Capture Activity',
        child: const Icon(Icons.camera_alt),
      ),
      body: Stack(
        children: [
          if (_lastCapturedImage != null)
            Positioned.fill(
              child: Image.network(
                _lastCapturedImage!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(),
              ),
            ),
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.camera_alt, size: 80, color: Colors.grey),
                const SizedBox(height: 24),
                const Text(
                  'Press the camera button below to capture current location',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18),
                ),
                const SizedBox(height: 16),
                Text(
                  'Camera simulation only - Shows random images',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
          if (_isCapturing)
            const Center(child: CircularProgressIndicator()),
        ],
      ),
    );
  }
}