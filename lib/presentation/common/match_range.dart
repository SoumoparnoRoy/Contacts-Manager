/// Where [query] sits in [text], ignoring case, as (start, end).
(int, int)? matchRange(String text, String query) {
  if (query.isEmpty) return null;
  final start = text.toLowerCase().indexOf(query.toLowerCase());
  return start < 0 ? null : (start, start + query.length);
}

/// Same rule as the database: the part before the @, unless [query] has one.
(int, int)? emailMatchRange(String email, String query) {
  if (query.contains('@')) return matchRange(email, query);
  final at = email.lastIndexOf('@');
  return at < 0 ? null : matchRange(email.substring(0, at), query);
}
