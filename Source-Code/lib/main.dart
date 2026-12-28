import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'data/repositories/app_database.dart';
import 'data/repositories/booking_repository.dart';
import 'services/backup_service.dart';
import 'services/csv_service.dart';
import 'services/notification_service.dart';
import 'state/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
    ),
  );

  final database = await AppDatabase.openDefault();
  final controller = AppController(
    repository: BookingRepository(database),
    notifications: LocalNotificationService(),
    backupService: BackupService(),
    csvService: CsvService(),
  );

  runApp(NotifyloopApp(controller: controller));
}
