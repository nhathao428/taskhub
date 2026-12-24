import 'package:flutter_test/flutter_test.dart';
import 'package:task_management_system/services/firebase/firebase_setup.dart';

void main() {
  // Bố cục như google-services.json thật, giá trị giả.
  final text = '${{
    'project_number': '1234567890',
    'project_id': 'demo-taskhub',
    'storage_bucket': 'demo-taskhub.firebasestorage.app',
  }} ${[
    {
      'client_info': {
        'mobilesdk_app_id': '1:1234567890:android:0a1b2c',
        'android_client_info': {'package_name': 'com.example.app'},
      },
      'oauth_client': <Object>[],
      'api_key': [
        {'current_key': 'demo_KEY-1'}
      ],
    }
  ]}';

  test('đọc đủ bốn giá trị từ google-services.json', () {
    final options = parseGoogleServices(text);
    expect(options.projectId, 'demo-taskhub');
    expect(options.messagingSenderId, '1234567890');
    expect(options.appId, '1:1234567890:android:0a1b2c');
    expect(options.apiKey, 'demo_KEY-1');
  });

  test('thiếu file thì báo rõ lệnh cần chạy', () {
    expect(
        () => parseGoogleServices(' '),
        throwsA(isA<StateError>().having(
            (e) => e.message, 'message', contains('google-services.json'))));
  });
}
