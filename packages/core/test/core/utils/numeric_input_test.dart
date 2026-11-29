import 'package:core/core/utils/numeric_input.dart';
import 'package:test/test.dart';

void main(){
  test('numeric syntax preserves zero, decimal comma and dot; invalid is not zero',(){
    expect(NumericInput.parseDecimal('0'),0);
    expect(NumericInput.parseDecimal(' 45,25 '),45.25);
    expect(NumericInput.parseDecimal('.5'),.5);
    expect(NumericInput.parseDecimal('45.'),45);
    for(final text in ['',' ','.',',','-1','1e2','1,2.3','NaN','Infinity','abc']){
      expect(NumericInput.parseDecimal(text),isNull,reason:text);
    }
    expect(NumericInput.parseInteger('0'),0);
    expect(NumericInput.parseInteger('12'),12);
    for(final text in ['','1.2','-1','1e2','2,0']){
      expect(NumericInput.parseInteger(text),isNull,reason:text);
    }
    for(final text in ['',',','.','45,','0.5']){
      expect(NumericInput.acceptsDraft(text),isTrue,reason:text);
    }
    expect(NumericInput.acceptsDraft('12a'),isFalse);
    expect(NumericInput.acceptsDraft('1,2',integer:true),isFalse);
    expect(NumericInput.acceptsDraft('',integer:true),isTrue);
  });
}
