import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'progress_chart_style.dart';

/// One time-based projection is used by both painting and touch selection.
class ProgressTimelineGeometry {
  ProgressTimelineGeometry(this.points,{required this.leftInset,this.rangeStart,this.rangeEnd})
    :bounds=ProgressChartStyle.bounds(points.map((p)=>p.value));
  final List<({DateTime date,double value})> points;
  final double leftInset;
  final DateTime? rangeStart,rangeEnd;
  final ProgressChartBounds bounds;
  static double chartWidth(double viewport,int pointCount,{required bool zoomed}) =>
      zoomed ? math.max(viewport,math.min(4200.0,pointCount*44.0+80)) : viewport;
  static double leftInsetFor(BuildContext context) => (MediaQuery.textScalerOf(context).scale(12)*4.2).clamp(44.0,88.0).toDouble();
  static const rightInset=14.0;
  static const verticalInset=18.0;
  DateTime get _first => rangeStart??points.first.date;
  double get span => ProgressChartStyle.elapsedDays(rangeEnd??points.last.date,_first);
  Offset at(int index,Size size){
    final dx=math.max(1.0,size.width-leftInset-rightInset);
    final dy=math.max(1.0,size.height-verticalInset*2);
    final fraction=span<=0?0.5:ProgressChartStyle.elapsedDays(points[index].date,_first)/span;
    final y=(points[index].value-bounds.minY)/(bounds.maxY-bounds.minY);
    return Offset(leftInset+fraction*dx,verticalInset+(1-y)*dy);
  }
  int nearest(Offset tap,Size size){
    var best=0;
    var distance=double.infinity;
    for(var i=0;i<points.length;i++){
      final p=at(i,size);
      // Prefer the date under the finger; distinguish same-time points by Y.
      final d=(p.dx-tap.dx).abs()*4+(p.dy-tap.dy).abs()*0.01;
      if(d<distance){distance=d;best=i;}
    }
    return best;
  }
}

class ProgressTimelinePainter extends CustomPainter {
  ProgressTimelinePainter({required this.geometry,required this.lineColor,
    required this.gridColor,required this.surface,required this.axisStyle,
    required this.scaler,this.selectedPointIndex=-1,this.breakBefore=const {}});
  final ProgressTimelineGeometry geometry;
  final Color lineColor,gridColor,surface;
  final TextStyle axisStyle;
  final TextScaler scaler;
  final int selectedPointIndex;
  final Set<int> breakBefore;

  @override
  void paint(Canvas canvas,Size size){
    paintAxes(canvas,size);
    paintSeries(canvas,size);
  }

  void paintAxes(Canvas canvas,Size size){
    final points=geometry.points;
    if(points.isEmpty||size.width<=0||size.height<=0)return;
    const inset=ProgressTimelineGeometry.verticalInset;
    final dy=math.max(1.0,size.height-inset*2);
    final guide=Paint()..color=gridColor..strokeWidth=1;
    final bounds=geometry.bounds;
    for(final level in [0.0,0.5,1.0]){
      final y=inset+dy*level;
      canvas.drawLine(Offset(geometry.leftInset,y),
        Offset(size.width-ProgressTimelineGeometry.rightInset,y),guide);
      final value=bounds.maxY-(bounds.maxY-bounds.minY)*level;
      final label=TextPainter(text:TextSpan(text:ProgressChartStyle.axisNumber(value),style:axisStyle),
        textDirection:TextDirection.ltr,textScaler:scaler,maxLines:1)
        ..layout(maxWidth:geometry.leftInset-4);
      label.paint(canvas,Offset(geometry.leftInset-4-label.width,
        (y-label.height/2).clamp(0.0,math.max(0.0,size.height-label.height)).toDouble()));
      label.dispose();
    }
  }

  void paintSeries(Canvas canvas,Size size){
    final points=geometry.points;
    if(points.isEmpty||size.width<=0||size.height<=0)return;
    const inset=ProgressTimelineGeometry.verticalInset;
    final guide=Paint()..color=gridColor..strokeWidth=1;
    Offset at(int i)=>geometry.at(i,size);
    final stroke=Paint()..color=lineColor..style=PaintingStyle.stroke
      ..strokeWidth=2.6..strokeCap=StrokeCap.round;
    final dots=Paint()..color=lineColor;
    if(points.length>1){
      final path=Path()..moveTo(at(0).dx,at(0).dy);
      for(var i=1;i<points.length;i++){
        if(breakBefore.contains(i)){path.moveTo(at(i).dx,at(i).dy);}
        else{path.lineTo(at(i).dx,at(i).dy);}
      }
      canvas.drawPath(path,stroke);
    }
    if(selectedPointIndex>=0&&selectedPointIndex<points.length){
      final p=at(selectedPointIndex);
      canvas.drawLine(Offset(p.dx,inset),Offset(p.dx,size.height-inset),guide);
    }
    for(var i=0;i<points.length;i++){
      final focused=i==selectedPointIndex;
      final point=at(i);
      canvas.drawCircle(point,focused?7.5:4.3,dots);
      if(focused)canvas.drawCircle(point,3.5,Paint()..color=surface);
    }
  }
  @override
  bool shouldRepaint(covariant ProgressTimelinePainter old) =>
    old.geometry!=geometry||old.selectedPointIndex!=selectedPointIndex||old.breakBefore!=breakBefore||
    old.lineColor!=lineColor||old.gridColor!=gridColor||old.surface!=surface||
    old.axisStyle!=axisStyle||old.scaler!=scaler;
}


/// Both sides share one projection and one Y scale. A missing observation
/// interrupts its line rather than fabricating a zero or connecting gaps.
class SideProgressTimelinePainter extends ProgressTimelinePainter {
  SideProgressTimelinePainter({required super.geometry,required super.lineColor,
    required super.gridColor,required super.surface,required super.axisStyle,
    required super.scaler,super.selectedPointIndex,required this.left,required this.right,required this.otherColor});
  final List<int?> left,right;
  final Color otherColor;

  @override
  void paintSeries(Canvas canvas,Size size){
    void draw(List<int?> indices,Color color,bool dashed){
      final paint=Paint()..color=color..strokeWidth=2.3..strokeCap=StrokeCap.round;
      Offset? previous;
      for(final index in indices){
        if(index==null){previous=null;continue;}
        final point=geometry.at(index,size);
        if(previous!=null){
          if(!dashed){canvas.drawLine(previous,point,paint);}
          else {
            final delta=point-previous;
            final distance=delta.distance;
            if(distance>0){
              for(var d=0.0;d<distance;d+=9){
                canvas.drawLine(previous+delta*(d/distance),
                  previous+delta*(math.min(d+5,distance)/distance),paint);
              }
            }
          }
        }
        if(dashed){
          canvas.drawRect(Rect.fromCenter(center:point,width:4,height:4),paint);
        }else{
          canvas.drawCircle(point,5,Paint()..color=color..style=PaintingStyle.stroke..strokeWidth=2);
        }
        previous=point;
      }
    }
    if(selectedPointIndex>=0&&selectedPointIndex<geometry.points.length){
      final p=geometry.at(selectedPointIndex,size);
      canvas.drawLine(Offset(p.dx,ProgressTimelineGeometry.verticalInset),Offset(p.dx,size.height-ProgressTimelineGeometry.verticalInset),Paint()..color=gridColor..strokeWidth=1.5);
    }
    draw(left,lineColor,false);
    draw(right,otherColor,true);
  }

  @override
  bool shouldRepaint(covariant ProgressTimelinePainter old) =>
    super.shouldRepaint(old)||old is! SideProgressTimelinePainter||
      old.left!=left||old.right!=right||old.otherColor!=otherColor;
}
