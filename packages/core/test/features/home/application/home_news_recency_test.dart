import 'package:core/features/home/application/home_dashboard_session_policy.dart';
import 'package:test/test.dart';
void main(){
  test('recent record uses calendar days, excludes future and old records',(){
    final now=DateTime(2026,11,30,12);
    expect(HomeDashboardSessionPolicy.isRecentNews(DateTime(2026,11,1),now),isTrue);
    expect(HomeDashboardSessionPolicy.isRecentNews(DateTime(2026,10,31,23,59),now),isFalse);
    expect(HomeDashboardSessionPolicy.isRecentNews(DateTime(2026,11,30,13),now),isFalse);
  });
}
