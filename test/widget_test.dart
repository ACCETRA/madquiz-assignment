import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:new_smart_tracker/main.dart';
import 'package:provider/provider.dart';

void main() {
  setUp(() {
    // Setup any mocks if needed
  });

  testWidgets('SmartTracker app initializes correctly', (WidgetTester tester) async {
    // Build our app with Provider
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (context) => AppState(),
        child: const SmartTrackerApp(),
      ),
    );

    // Verify the app title
    expect(find.text('SmartTracker'), findsOneWidget);

    // Verify tabs exist
    expect(find.byType(TabBarView), findsOneWidget);

    // Verify the three main tabs
    expect(find.text('Map'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Capture'), findsOneWidget);

    // Verify refresh button in app bar
    expect(find.byIcon(Icons.refresh), findsOneWidget);
  });

  testWidgets('ActivityListItem displays correctly', (WidgetTester tester) async {
    final testActivity = Activity(
      id: '1',
      latitude: 40.7128,
      longitude: -74.0060,
      imagePath: 'test.jpg',
      timestamp: DateTime.now(),
      remoteImageUrl: 'https://example.com/image.jpg',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ActivityListItem(activity: testActivity),
        ),
      ),
    );

    // Verify activity details are displayed
    expect(find.text('Location: 40.7128, -74.0060'), findsOneWidget);
    expect(find.byIcon(Icons.delete), findsOneWidget);
  });

  testWidgets('Search functionality in HistoryScreen', (WidgetTester tester) async {
    // Create a mock app state with activities
    final mockAppState = AppState();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: mockAppState,
        child: MaterialApp(
          home: Scaffold(body: HistoryScreen()),
        ),
      ),
    );

    // Find search field
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byIcon(Icons.search), findsOneWidget);
    expect(find.byIcon(Icons.calendar_today), findsOneWidget);
  });

  testWidgets('CameraScreen displays capture button', (WidgetTester tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (context) => AppState(),
        child: MaterialApp(
          home: CameraScreen(),
        ),
      ),
    );

    // Verify camera icon and text
    expect(find.byIcon(Icons.camera_alt), findsNWidgets(2)); // One in screen, one in FAB
    expect(find.text('Press the camera button below to capture current location'), findsOneWidget);

    // Verify FAB exists
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });
}