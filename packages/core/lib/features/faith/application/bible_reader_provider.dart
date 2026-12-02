import 'package:core/core/services/core_preferences.dart';
import 'package:riverpod/riverpod.dart';
import 'package:core/features/faith/application/daily_verse_provider.dart';
import 'package:core/features/faith/application/bible_init_provider.dart';
import 'package:core/domain/models/verse.dart';

class BibleReaderState {
  final List<String> books;
  final String? selectedBook;
  final List<int> chapters;
  final int? selectedChapter;
  final List<Verse> verses;
  final bool isLoading;

  BibleReaderState({
    this.books = const [],
    this.selectedBook,
    this.chapters = const [],
    this.selectedChapter,
    this.verses = const [],
    this.isLoading = true,
  });

  BibleReaderState copyWith({
    List<String>? books,
    String? selectedBook,
    List<int>? chapters,
    int? selectedChapter,
    List<Verse>? verses,
    bool? isLoading,
  }) {
    return BibleReaderState(
      books: books ?? this.books,
      selectedBook: selectedBook ?? this.selectedBook,
      chapters: chapters ?? this.chapters,
      selectedChapter: selectedChapter ?? this.selectedChapter,
      verses: verses ?? this.verses,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

class BibleReaderNotifier extends AsyncNotifier<BibleReaderState> {
  int _request=0;
  static const _bookKey='stk_bible_reader_book',_chapterKey='stk_bible_reader_chapter';
  @override
  Future<BibleReaderState> build() async {
    _request++;
    final enabled=ref.watch(faithModuleEnabledProvider);
    final init=ref.watch(bibleInitProvider);
    if(!enabled||!init.isReady)return BibleReaderState(isLoading:enabled&&init.status==BibleDbStatus.loading);
    final repo=ref.read(bibleRepositoryProvider);
    final books=await repo.getBooks();
    if(books.isEmpty)return BibleReaderState(isLoading:false);
    String? savedBook;int? savedChapter;
    try{final prefs=await CorePreferences.getInstance();savedBook=prefs.getString(_bookKey);savedChapter=prefs.getInt(_chapterKey);}catch(_){}
    final book=books.contains(savedBook)?savedBook!:books.first;
    final chapters=await repo.getChapters(book);
    final chapter=chapters.contains(savedChapter)?savedChapter!:chapters.firstOrNull;
    final verses=chapter==null?const <Verse>[]:await repo.getVerses(book,chapter);
    return BibleReaderState(books:books,selectedBook:book,chapters:chapters,selectedChapter:chapter,verses:verses,isLoading:false);
  }
  Future<void> _select(String book,int? chapter)async{
    final current=state.value;
    if(current==null||!current.books.contains(book)||!ref.read(faithModuleEnabledProvider))return;
    final request=++_request;
    state=const AsyncValue.loading();
    try{
      final repo=ref.read(bibleRepositoryProvider);
      final chapters=await repo.getChapters(book);
      final selected=chapters.contains(chapter)?chapter:chapters.firstOrNull;
      final verses=selected==null?const <Verse>[]:await repo.getVerses(book,selected);
      if(request!=_request||!ref.read(faithModuleEnabledProvider))return;
      state=AsyncValue.data(BibleReaderState(books:current.books,selectedBook:book,chapters:chapters,selectedChapter:selected,verses:verses,isLoading:false));
      if(selected!=null){try{final prefs=await CorePreferences.getInstance();if(request==_request){await prefs.setString(_bookKey,book);await prefs.setInt(_chapterKey,selected);}}catch(_){}}
    }catch(error,stack){if(request==_request)state=AsyncValue.error(error,stack);}
  }
  Future<void> selectBook(String book)=>_select(book,null);
  Future<void> selectChapter(int chapter)async{
    final book=state.value?.selectedBook;
    if(book!=null)await _select(book,chapter);
  }
}

final bibleReaderProvider = AsyncNotifierProvider<BibleReaderNotifier, BibleReaderState>(BibleReaderNotifier.new);
