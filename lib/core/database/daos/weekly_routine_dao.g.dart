// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'weekly_routine_dao.dart';

// ignore_for_file: type=lint
mixin _$WeeklyRoutineDaoMixin on DatabaseAccessor<AppDatabase> {
  $WeeklyRoutineItemsTable get weeklyRoutineItems =>
      attachedDatabase.weeklyRoutineItems;
  $ExpensesTable get expenses => attachedDatabase.expenses;
  $RoutineOccurrencesTable get routineOccurrences =>
      attachedDatabase.routineOccurrences;
  WeeklyRoutineDaoManager get managers => WeeklyRoutineDaoManager(this);
}

class WeeklyRoutineDaoManager {
  final _$WeeklyRoutineDaoMixin _db;
  WeeklyRoutineDaoManager(this._db);
  $$WeeklyRoutineItemsTableTableManager get weeklyRoutineItems =>
      $$WeeklyRoutineItemsTableTableManager(
        _db.attachedDatabase,
        _db.weeklyRoutineItems,
      );
  $$ExpensesTableTableManager get expenses =>
      $$ExpensesTableTableManager(_db.attachedDatabase, _db.expenses);
  $$RoutineOccurrencesTableTableManager get routineOccurrences =>
      $$RoutineOccurrencesTableTableManager(
        _db.attachedDatabase,
        _db.routineOccurrences,
      );
}
