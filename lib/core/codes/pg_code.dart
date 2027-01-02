// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4417 -- the standard Postgres and PostgREST codes the app reacts to, spelled once. A code
// the server raises of its own is a [DkCode] (generated from the migrations).

/// SQLSTATE and PostgREST codes the app reads.
abstract final class PgCode {
  /// `insufficient_privilege`: the caller may not.
  static const insufficientPrivilege = '42501';

  /// `invalid_parameter_value`.
  static const invalidParameterValue = '22023';

  /// `invalid_text_representation`: a text that is no value of its type, an id that is no uuid for example.
  static const invalidTextRepresentation = '22P02';

  /// `serialization_failure`: the transaction is retried.
  static const serializationFailure = '40001';

  /// `read_only_sql_transaction`: a change in a call that may only read, as every call of a visitor is.
  static const readOnlyTransaction = '25006';

  /// `undefined_function`: a server that does not have the function yet.
  static const undefinedFunction = '42883';

  /// `undefined_column`.
  static const undefinedColumn = '42703';

  /// `feature_not_supported`.
  static const featureNotSupported = '0A000';

  /// `object_not_in_prerequisite_state`.
  static const objectNotInPrerequisiteState = '55000';

  /// `object_in_use`: the row is used by others and keeps its shape (0338: a
  /// mapped account).
  static const objectInUse = '55006';

  /// `unique_violation`.
  static const uniqueViolation = '23505';

  /// `foreign_key_violation`: the row names one that is not there, or not of the same business.
  static const foreignKeyViolation = '23503';

  /// `check_violation`: a CHECK constraint refused the row (a name left empty, a bound passed).
  static const checkViolation = '23514';

  /// `exclusion_violation`: an exclusion constraint (two bookings of one
  /// place that overlap) refused the row.
  static const exclusionViolation = '23P01';

  /// `undefined_table`: the relation does not exist (a schema not installed).
  static const undefinedTable = '42P01';

  /// `invalid_authorization_specification`.
  static const invalidAuthorization = '28000';

  /// `raise_exception`: a bare `raise exception`, never a refusal the app maps.
  static const raiseException = 'P0001';

  /// A row that must be there was not found.
  static const noDataFound = 'P0002';

  /// PostgREST: a read embeds a table it finds no relationship to.
  static const pgrstNoRelationship = 'PGRST200';

  /// PostgREST: the function is not in the schema cache.
  static const pgrstFunctionNotFound = 'PGRST202';

  /// PostgREST: the table is not in the schema cache (a server from before it).
  static const pgrstTableNotFound = 'PGRST205';

  /// PostgREST: it could not connect to the database.
  static const pgrstNoConnection = 'PGRST000';

  /// PostgREST: an internal connection error.
  static const pgrstInternalConnection = 'PGRST001';

  /// PostgREST: it could not connect to the database for the schema cache.
  static const pgrstSchemaCacheConnection = 'PGRST002';

  /// PostgREST: a timeout acquiring a connection from the pool.
  static const pgrstPoolTimeout = 'PGRST003';

  /// `query_canceled`: the server stopped the statement, over its time limit.
  static const queryCanceled = '57014';

  /// `too_many_connections`: the database took no further connection.
  static const tooManyConnections = '53300';

  /// `admin_shutdown`: the server ended the connection.
  static const adminShutdown = '57P01';

  /// `crash_shutdown`: the server ended the connection after a crash of its own.
  static const crashShutdown = '57P02';

  /// `cannot_connect_now`: the server is starting or stopping.
  static const cannotConnectNow = '57P03';

  /// The codes after which nothing of the request stays: the database undid it, or never began it.
  static const undidEverything = {
    queryCanceled,
    tooManyConnections,
    pgrstNoConnection,
    pgrstInternalConnection,
    pgrstSchemaCacheConnection,
    pgrstPoolTimeout,
  };

  /// An SQLSTATE of the class `connection_exception`.
  static final _connectionException = RegExp(r'^08[0-9A-Z]{3}$');

  /// Whether [code] says the connection to the database broke: whether the request was carried out is unknown.
  static bool connectionBroke(String? code) =>
      code != null &&
      (code == adminShutdown ||
          code == crashShutdown ||
          code == cannotConnectNow ||
          _connectionException.hasMatch(code));

  /// PostgREST: the JWT is expired or invalid.
  static const pgrstJwtExpired = 'PGRST301';

  /// PostgREST: the JWT is not valid for this request.
  static const pgrstJwtInvalid = 'PGRST302';
}
