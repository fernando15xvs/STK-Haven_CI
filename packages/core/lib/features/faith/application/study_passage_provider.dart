import 'package:core/domain/models/verse.dart';
import 'package:core/features/faith/application/bible_init_provider.dart';
import 'package:core/features/faith/application/daily_verse_provider.dart';
import 'package:riverpod/riverpod.dart';

/// Resolve only references against the existing licensed local database.
class StudyPassageReference{
  final String book;final int chapter;final int? first,last;
  const StudyPassageReference(this.book,this.chapter,[this.first,this.last]);
  static StudyPassageReference parse(String raw){
    final match=RegExp(r'^(.+?)\s+(\d+)(?::(\d+)(?:[-–](\d+))?)?$').firstMatch(raw.trim());
    if(match==null)throw const FormatException('Referencia no válida');
    final chapter=int.parse(match.group(2)!);
    final first=int.tryParse(match.group(3)??'');
    final last=int.tryParse(match.group(4)??'')??first;
    if(chapter<1||(first!=null&&(first<1||last!<first)))throw const FormatException('Referencia no válida');
    return StudyPassageReference(match.group(1)!,chapter,first,last);
  }
  static String normalize(String raw){
    var value=raw.trim().toLowerCase().replaceAll('á','a').replaceAll('é','e').replaceAll('í','i').replaceAll('ó','o').replaceAll('ú','u');
    value=value.replaceFirst(RegExp(r'^iii[.\s]+'),'3 ').replaceFirst(RegExp(r'^ii[.\s]+'),'2 ').replaceFirst(RegExp(r'^i[.\s]+'),'1 ');
    final prefix=RegExp(r'^([123])(?:[oaªº.]*)\s*').firstMatch(value);
    if(prefix!=null)value='${prefix.group(1)} ${value.substring(prefix.end)}';
    if(value.startsWith('cantar de')||value=='cantar')value='cantares';
    if(value=='salmo')value='salmos';
    return value.replaceAll(RegExp(r'\s+'),' ').trim();
  }
}
final studyPassageProvider=FutureProvider.autoDispose.family<List<Verse>,String>((ref,reference)async{
  if(!ref.watch(faithModuleEnabledProvider)||!ref.watch(bibleInitProvider).isReady)return const [];
  final location=StudyPassageReference.parse(reference);
  final repository=ref.read(bibleRepositoryProvider);
  final books=await repository.getBooks();
  final book=books.where((b)=>StudyPassageReference.normalize(b)==StudyPassageReference.normalize(location.book)).firstOrNull;
  if(book==null)throw StateError('Libro no disponible');
  final verses=await repository.getVerses(book,location.chapter);
  final selected=verses.where((v)=>location.first==null||(v.verse>=location.first!&&v.verse<=location.last!)).toList();
  if(selected.isEmpty||(location.first!=null&&(selected.first.verse!=location.first||selected.last.verse!=location.last||selected.length!=location.last!-location.first!+1)))throw StateError('Pasaje no disponible');
  return selected;
});
