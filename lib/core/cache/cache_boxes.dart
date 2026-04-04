import 'package:hive/hive.dart';

class CacheBoxes {
  static const documents = 'cache_documents';
  static const balances = 'cache_balances';
  static const ledger = 'cache_ledger';
  static const skus = 'cache_skus';
  static const locations = 'cache_locations';
  static const audit = 'cache_audit';
  static const tasks = 'cache_tasks';

  static Future<void> ensureOpen() async {
    await Future.wait([
      Hive.openBox<String>(documents),
      Hive.openBox<String>(balances),
      Hive.openBox<String>(ledger),
      Hive.openBox<String>(skus),
      Hive.openBox<String>(locations),
      Hive.openBox<String>(audit),
      Hive.openBox<String>(tasks),
    ]);
  }
}
