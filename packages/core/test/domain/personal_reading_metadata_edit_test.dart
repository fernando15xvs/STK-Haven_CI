import 'package:core/domain/models/personal_reading_document.dart';
import 'package:test/test.dart';

void main() {
  test('metadata edit retains goal date, pages, notes and sessions; new goal restarts only its date', () {
    final start=DateTime(2026,11,1),now=DateTime(2026,11,28);
    final book=PersonalReadingDocument(id:'book',title:'Old',originalFileName:'book.pdf',
      localPath:'book.pdf',importedAt:start,goalStartedAt:start,goalDays:30,
      totalPages:100,currentPage:20,pageNotes:const {20:'note'});
    final renamed=book.editMetadata(title:'New',author:'Author',goalDays:30,now:now);
    expect(renamed.goalStartedAt,start);
    expect(renamed.currentPage,20);
    expect(renamed.pageNotes,book.pageNotes);
    expect(renamed.pagesPerDayAt(now),book.pagesPerDayAt(now));
    final changed=renamed.editMetadata(title:'New',author:'Author',goalDays:60,now:now);
    expect(changed.goalStartedAt,now);
    expect(changed.goalDays,60);
    expect(changed.currentPage,20);
  });
}
