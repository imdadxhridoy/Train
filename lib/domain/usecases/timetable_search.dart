import '../entities/timetable.dart';

final _bnDigits = RegExp('[০-৯]');

/// Bangla digits → ASCII, so "৭১৫" finds train 715.
String asciiDigits(String s) =>
    s.replaceAllMapped(_bnDigits, (m) => '${m[0]!.codeUnitAt(0) - 0x09E6}');

/// True when [query] matches the train number, name or end stations
/// (English case-insensitive, Bangla as typed). An empty query matches all.
bool timetableMatches(TimetableEntry e, String query) {
  final raw = query.trim();
  if (raw.isEmpty) return true;
  final q = asciiDigits(raw).toLowerCase();
  bool has(String? s) => s != null && s.toLowerCase().contains(q);
  bool hasBn(String? s) => s != null && s.contains(raw);
  return e.trainNumber.toLowerCase().contains(q) ||
      has(e.nameEn) ||
      hasBn(e.nameBn) ||
      has(e.originName) ||
      has(e.destinationName) ||
      hasBn(e.originNameBn) ||
      hasBn(e.destinationNameBn);
}
