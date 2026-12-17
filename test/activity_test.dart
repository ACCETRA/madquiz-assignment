import 'package:flutter_test/flutter_test.dart';
import 'package:new_smart_tracker/main.dart';

void main() {
  test('fromJson accepts whole-number coordinates from the API', () {
    final a = Activity.fromJson({'id': 'x', 'latitude': 33, 'longitude': 73, 'timestamp': '2026-12-17T10:00:00Z'});
    expect(a.latitude, 33.0);
    expect(a.key, 'x');
  });

  test('a cached copy without an id keys on time and photo', () {
    final t = DateTime.utc(2026, 12, 17);
    final a = Activity(latitude: 1, longitude: 2, imagePath: '/p.jpg', timestamp: t);
    expect(a.key, Activity.fromJson(a.toJson()).key);
  });
}
