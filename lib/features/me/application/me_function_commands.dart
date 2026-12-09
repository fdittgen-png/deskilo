// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4758 -- the person shows or hides a function of their Me space, for themself.
import '../domain/me_functions.dart';

class MeFunctionCommands {
  const MeFunctionCommands(this._repository);

  final MeFunctionsRepository _repository;

  /// Shows or hides [function]; answers the functions hidden after the change.
  Future<Set<MeFunction>> set(MeFunction function, {required bool shown}) =>
      _repository.set(function, shown: shown);
}
