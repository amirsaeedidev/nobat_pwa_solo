import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets(
    'Selector does not rebuild when an unrelated provider field changes',
    (tester) async {
      final state = _SelectorTestState();
      var builds = 0;

      await tester.pumpWidget(
        ChangeNotifierProvider<_SelectorTestState>.value(
          value: state,
          child: MaterialApp(
            home: Selector<_SelectorTestState, int>(
              selector: (_, value) => value.selectedValue,
              builder: (_, selectedValue, __) {
                builds++;
                return Text('selected:$selectedValue');
              },
            ),
          ),
        ),
      );

      expect(builds, 1);
      expect(find.text('selected:0'), findsOneWidget);

      state.updateUnrelatedValue();
      await tester.pump();

      expect(builds, 1);
      expect(find.text('selected:0'), findsOneWidget);

      state.updateSelectedValue();
      await tester.pump();

      expect(builds, 2);
      expect(find.text('selected:1'), findsOneWidget);
    },
  );
}

class _SelectorTestState extends ChangeNotifier {
  int selectedValue = 0;
  int unrelatedValue = 0;

  void updateSelectedValue() {
    selectedValue++;
    notifyListeners();
  }

  void updateUnrelatedValue() {
    unrelatedValue++;
    notifyListeners();
  }
}
