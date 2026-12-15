import 'database.dart';
import 'models.dart';

/// Việc B chờ việc A: B mờ đi, ghi "Chờ: A" cho đến khi A xong.
/// Không cho tạo vòng (A chờ B, B chờ A).
class DependencyCycle implements Exception {
  const DependencyCycle();
  @override
  String toString() => 'Tạo vòng chờ';
}

/// Thêm "[task] chờ [dependsOn]" có tạo vòng không (kể cả chờ chính nó).
bool createsCycle(Map<int, Set<int>> deps, int task, int dependsOn) {
  if (task == dependsOn) return true;
  // Từ dependsOn đi theo các việc nó đang chờ, nếu gặp task thì thành vòng.
  final seen = <int>{};
  final stack = [dependsOn];
  while (stack.isNotEmpty) {
    final x = stack.removeLast();
    if (x == task) return true;
    if (!seen.add(x)) continue;
    stack.addAll(deps[x] ?? const {});
  }
  return false;
}

/// Các việc [taskId] còn đang chờ (chưa xong, chưa vào thùng rác).
List<Task> waitingFor(Map<int, Set<int>> deps, int taskId, Task? Function(int id) byId) => [
      for (final d in deps[taskId] ?? const <int>{})
        if (byId(d) case final t? when !t.done && t.deletedAt == null) t,
    ];

extension DepsDb on AppDatabase {
  /// task_id → các việc nó chờ.
  Future<Map<int, Set<int>>> getDeps() async {
    final rows = await (await db).query('task_deps');
    final out = <int, Set<int>>{};
    for (final r in rows) {
      (out[r['task_id'] as int] ??= {}).add(r['depends_on'] as int);
    }
    return out;
  }

  /// Đặt lại toàn bộ việc mà [taskId] chờ. Ném [DependencyCycle] nếu tạo vòng.
  Future<void> setDeps(int taskId, Set<int> dependsOn) async {
    final d = await db;
    await d.transaction((txn) async {
      final rows = await txn.query('task_deps');
      final all = <int, Set<int>>{};
      for (final r in rows) {
        (all[r['task_id'] as int] ??= {}).add(r['depends_on'] as int);
      }
      all.remove(taskId);
      final added = <int>{};
      for (final x in dependsOn) {
        if (createsCycle({...all, taskId: added}, taskId, x)) throw const DependencyCycle();
        added.add(x);
      }
      await txn.delete('task_deps', where: 'task_id = ?', whereArgs: [taskId]);
      for (final x in dependsOn) {
        await txn.insert('task_deps', {'task_id': taskId, 'depends_on': x});
      }
    });
  }

  /// Việc đang chờ [taskId].
  Future<List<int>> dependentsOf(int taskId) async {
    final rows = await (await db).query('task_deps', columns: ['task_id'], where: 'depends_on = ?', whereArgs: [taskId]);
    return rows.map((r) => r['task_id'] as int).toList();
  }

  /// [taskId] còn chờ việc nào chưa xong không.
  Future<bool> isWaiting(int taskId) async {
    final rows = await (await db).rawQuery(
        'SELECT 1 FROM task_deps d JOIN tasks t ON t.id = d.depends_on '
        'WHERE d.task_id = ? AND t.done = 0 AND t.deleted_at IS NULL LIMIT 1',
        [taskId]);
    return rows.isNotEmpty;
  }
}
