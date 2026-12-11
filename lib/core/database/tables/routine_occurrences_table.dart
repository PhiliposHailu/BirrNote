import 'package:drift/drift.dart';
import 'expenses_table.dart';
import 'weekly_routine_items_table.dart';

class RoutineOccurrences extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get routineItemId => integer().nullable().references(
    WeeklyRoutineItems,
    #id,
    onDelete: KeyAction.setNull,
  )();
  DateTimeColumn get occurrenceDate => dateTime()();
  TextColumn get plannedTitle => text().withLength(min: 1, max: 120)();
  RealColumn get plannedAmount => real()();
  TextColumn get plannedCategory =>
      text().withDefault(const Constant('Others'))();

  // 'pending' | 'accepted' | 'edited' | 'skipped'
  TextColumn get status => text().withDefault(const Constant('pending'))();
  IntColumn get loggedExpenseId => integer().nullable().references(
    Expenses,
    #id,
    onDelete: KeyAction.setNull,
  )();
  DateTimeColumn get resolvedAt => dateTime().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {routineItemId, occurrenceDate},
  ];
}
