/// Thrown when a rule says no ("This outing is full.") or the server can't
/// be reached. The screens show [message] to the user as is.
class RuleError implements Exception {
  RuleError(this.message);
  final String message;

  @override
  String toString() => message;
}
