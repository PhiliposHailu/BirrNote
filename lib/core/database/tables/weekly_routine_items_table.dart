import 'package:drift/drift.dart';

class WeeklyRoutineItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withLength(min: 1, max: 120)();
  RealColumn get amount => real()();
  TextColumn get category => text().withDefault(const Constant('Others'))();

  // 7-bit weekday bitmask: Mon=1 (1<<0) .. Sun=64 (1<<6)
  IntColumn get daysMask => integer().withDefault(const Constant(127))();
  BoolColumn get isEnabled => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();
}
