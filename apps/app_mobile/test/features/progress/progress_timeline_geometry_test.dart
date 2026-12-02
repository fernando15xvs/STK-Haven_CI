import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/progress_timeline.dart';

void main(){
  test('real elapsed dates control positions and hit testing',(){
    final first=DateTime(2026,10,1);
    final geometry=ProgressTimelineGeometry([
      (date:first,value:30.0),
      (date:first.add(const Duration(days:1)),value:33.0),
      (date:first.add(const Duration(days:20)),value:40.0),
    ],leftInset:50);
    const size=Size(300,180);
    final a=geometry.at(0,size),b=geometry.at(1,size),c=geometry.at(2,size);
    expect((b.dx-a.dx)/(c.dx-a.dx),closeTo(0.05,0.0001));
    expect(geometry.nearest(a,size),0);
    expect(geometry.nearest(b,size),1);
    expect(geometry.nearest(c,size),2);
    expect(c.dx,lessThan(size.width));
    expect(a.dx,greaterThan(0));
  });
  test('side chart retains missing endpoint dates and bounded zoom',(){
    final first=DateTime(2026,10,1);
    final last=DateTime(2026,10,21);
    final geometry=ProgressTimelineGeometry([
      (date:DateTime(2026,10,6),value:30.0),
      (date:DateTime(2026,10,16),value:40.0),
    ],leftInset:50,rangeStart:first,rangeEnd:last);
    const size=Size(300,180);
    final a=geometry.at(0,size),b=geometry.at(1,size);
    expect(a.dx,closeTo(50+236*.25,.001));
    expect(b.dx,closeTo(50+236*.75,.001));
    expect(ProgressTimelineGeometry.chartWidth(300,500,zoomed:true),4200);
    expect(ProgressTimelineGeometry.chartWidth(300,500,zoomed:false),300);
  });
  test('single and flat observations have safe positions',(){
    final geometry=ProgressTimelineGeometry([
      (date:DateTime(2026,11,1),value:40.0),
    ],leftInset:50);
    expect(geometry.at(0,const Size(300,180)).dx.isFinite,isTrue);
    expect(geometry.bounds.maxY,greaterThan(40));
    expect(geometry.bounds.minY,lessThan(40));
  });
}
