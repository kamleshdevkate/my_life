import 'package:flutter_test/flutter_test.dart';
import 'package:my_life/app/app.dart';

void main() {
  testWidgets('shows Firebase setup instructions until configured', (
    tester,
  ) async {
    await tester.pumpWidget(const MyLifeApp(firebaseConfigured: false));

    expect(find.text('Connect a Firebase project'), findsOneWidget);
    expect(
      find.textContaining('No Firebase values have been invented.'),
      findsOneWidget,
    );
  });
}
