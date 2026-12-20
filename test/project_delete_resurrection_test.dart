import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:assist_interiors_dashboard/core/services/storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'assist_clean_delivery_wiped_v3': true,
    });
    await StorageService.init(await SharedPreferences.getInstance());
    await StorageService.clearAll();
  });

  test(
    'Trashing a project blocks in-flight stale remote snapshot from resurrecting it, while restore brings it back immediately',
    () async {
      final adarsh = <String, dynamic>{
        'id': 'proj_adarsh_1',
        'name': 'Adarsh',
        'client': 'Adarsh',
        'status': 'Ongoing',
      };
      final other = <String, dynamic>{
        'id': 'proj_other_1',
        'name': 'Brigade Villa',
        'client': 'Mehta',
        'status': 'Ongoing',
      };
      await StorageService.saveProjects([adarsh, other]);

      // Delete (trash) Adarsh
      await StorageService.trashProjectCascade(adarsh);
      expect(
        StorageService.getProjects().any((p) => p['name'] == 'Adarsh'),
        isFalse,
      );

      // Simulate an in-flight stale Firestore snapshot still containing Adarsh
      await StorageService.applyRemoteCollection('projects', [adarsh, other]);
      expect(
        StorageService.getProjects().any((p) => p['name'] == 'Adarsh'),
        isFalse,
      );
      expect(
        StorageService.getProjects().any((p) => p['name'] == 'Brigade Villa'),
        isTrue,
      );

      // Restoring from trash immediately allows Adarsh back
      final trashEntry = StorageService.getTrashItems().first;
      await StorageService.restoreTrashItem(trashEntry['trashId'].toString());
      expect(
        StorageService.getProjects().any((p) => p['name'] == 'Adarsh'),
        isTrue,
      );
    },
  );
}
