import 'package:bd_train_tracker/domain/entities/timetable.dart';
import 'package:bd_train_tracker/domain/usecases/timetable_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const e = TimetableEntry(
    trainNumber: '715',
    nameEn: 'Kapotaksha Express',
    nameBn: 'কপোতাক্ষ এক্সপ্রেস',
    serviceType: 'intercity',
    originName: 'Khulna',
    originNameBn: 'খুলনা',
    destinationName: 'Rajshahi',
    destinationNameBn: 'রাজশাহী',
    departureTime: '06:45',
    arrivalTime: '12:20',
    weeklyOffDay: 'Friday',
    verificationStatus: 'official_pdf_transcription',
    effectiveNote: '',
  );

  test('matches number (incl. Bangla digits), names and stations', () {
    expect(timetableMatches(e, ''), isTrue);
    expect(timetableMatches(e, '715'), isTrue);
    expect(timetableMatches(e, '৭১৫'), isTrue);
    expect(timetableMatches(e, 'kapot'), isTrue);
    expect(timetableMatches(e, 'কপোতাক্ষ'), isTrue);
    expect(timetableMatches(e, 'rajshahi'), isTrue);
    expect(timetableMatches(e, 'খুলনা'), isTrue);
    expect(timetableMatches(e, 'sylhet'), isFalse);
  });

  test('asciiDigits converts Bangla digits only', () {
    expect(asciiDigits('ট্রেন ৭০১'), 'ট্রেন 701');
  });
}
