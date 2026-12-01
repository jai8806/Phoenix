import 'package:material_ui/material_ui.dart';

/// The NCC emblem.
class NccLogo extends StatelessWidget {
  const NccLogo({super.key, this.height = 48});

  final double height;

  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/images/ncc_logo.png',
        height: height,
        semanticLabel: 'NCC emblem',
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => SizedBox(height: height, width: height * 0.72),
      );
}
