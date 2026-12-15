import 'package:eden_bible/features/eden_ai/domain/eden_ai_diagram.dart';
import 'package:eden_bible/features/eden_ai/domain/eden_ai_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const kjvContext = [
    EdenAiContextItem(
      sourceType: EdenAiSourceType.scripture,
      label: 'Genesis 6:15',
      content: 'The length of the ark shall be three hundred cubits.',
      translation: 'KJV',
      verified: true,
      source: 'local Bible database',
    ),
  ];

  test('accepts diagram facts only when references match local KJV context',
      () {
    final spec = EdenAiDiagramSpec.tryParse(
      '''
{"title":"Ark dimensions","references":["Genesis 6:15","Exodus 26:1"],
"elements":[
{"label":"Length","detail":"Ark length","reference":"Genesis 6:15",
"evidence":"explicit","measurement":"300 cubits","x":0.1,"y":0.1,
"width":0.8,"height":0.3},
{"label":"Unsupported","detail":"Not supplied","reference":"Exodus 26:1",
"evidence":"explicit","measurement":null,"x":0.1,"y":0.5,
"width":0.8,"height":0.3}],
"insufficientInformation":true}
''',
      context: kjvContext,
    );

    expect(spec, isNotNull);
    expect(spec!.references, ['Genesis 6:15']);
    expect(spec.elements, hasLength(1));
    expect(spec.elements.single.measurement, '300 cubits');
    expect(spec.insufficientInformation, isTrue);
  });

  test('rejects diagram coordinates outside the drawable surface', () {
    final spec = EdenAiDiagramSpec.tryParse(
      '''
{"title":"Invalid drawing","references":["Genesis 6:15"],
"elements":[{"label":"Ark","detail":"Length","reference":"Genesis 6:15",
"evidence":"estimated","measurement":"300 cubits","x":0.8,"y":0.8,
"width":0.5,"height":0.5}],"insufficientInformation":false}
''',
      context: kjvContext,
    );

    expect(spec, isNull);
  });
}
