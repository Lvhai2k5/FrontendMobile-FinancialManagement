import '../models/family_model.dart';

/// Finds explicit family names in a transcript, preferring the longest match.
/// Equal best matches are returned together so the caller can avoid guessing.
List<FamilySummaryModel> matchVoiceFamilies(
    String transcript, List<FamilySummaryModel> families) {
  String normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();

  final text = ' ${normalize(transcript)} ';
  var bestLength = 0;
  final matches = <FamilySummaryModel>[];
  for (final family in families) {
    final name = normalize(family.name);
    if (name.isEmpty) continue;
    // A one-character family name is too common to match without context.
    final query = name.runes.length == 1 ? 'gia đình $name' : name;
    if (!text.contains(' $query ')) continue;
    final length = query.runes.length;
    if (length > bestLength) {
      matches.clear();
      bestLength = length;
    }
    if (length == bestLength) matches.add(family);
  }
  return matches;
}

enum VoiceFamilyError { ambiguous, forbidden, noWritableFamily }

({int? familyId, VoiceFamilyError? error}) selectVoiceFamily(
  String transcript,
  List<FamilySummaryModel> families,
  bool Function(int familyId) canWrite,
) {
  final matches = matchVoiceFamilies(transcript, families);
  if (matches.length > 1) {
    return (familyId: null, error: VoiceFamilyError.ambiguous);
  }
  if (matches.isNotEmpty) {
    final familyId = matches.single.familyId;
    return canWrite(familyId)
        ? (familyId: familyId, error: null)
        : (familyId: null, error: VoiceFamilyError.forbidden);
  }
  for (final family in families) {
    if (canWrite(family.familyId)) return (familyId: family.familyId, error: null);
  }
  return (familyId: null, error: VoiceFamilyError.noWritableFamily);
}
