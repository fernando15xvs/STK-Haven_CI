class PrivateJournalEntry {
  final String id;
  final DateTime createdAt;
  final String kind;
  final String text;
  final String title;
  final List<String> tags;
  final bool pinned;
  const PrivateJournalEntry({required this.id,required this.createdAt,required this.kind,required this.text,this.title='',this.tags=const [],this.pinned=false});
  Map<String,dynamic> toJson()=>{'id':id,'createdAt':createdAt.toIso8601String(),'kind':kind,'text':text,'title':title,'tags':tags,'pinned':pinned};
  factory PrivateJournalEntry.fromJson(Map<String,dynamic> json)=>PrivateJournalEntry(
    id:'${json['id']??''}',createdAt:DateTime.tryParse('${json['createdAt']}')??DateTime.fromMillisecondsSinceEpoch(0),
    kind:'${json['kind']??'Nota'}',text:'${json['text']??''}',title:'${json['title']??''}',tags:(json['tags'] as List? ??const []).whereType<String>().where((t)=>t.trim().isNotEmpty).toList(),pinned:json['pinned']==true);
}
