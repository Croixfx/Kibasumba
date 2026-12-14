import 'package:flutter/material.dart';

/// The app's main colour: a teal.
const kBrandColor = Colors.teal;

/// The logo mark (cross with mother and child), without the wordmark.
class BrandMark extends StatelessWidget {
  final double height;

  const BrandMark({super.key, this.height = 32});

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/images/logo_mark.png',
    height: height,
    semanticLabel: 'Kibasumba',
  );
}

/// An app-bar title: the mark next to the screen's name.
class BrandTitle extends StatelessWidget {
  final String text;

  const BrandTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const BrandMark(height: 30),
      const SizedBox(width: 10),
      Flexible(child: Text(text, overflow: TextOverflow.ellipsis)),
    ],
  );
}

/// Shown while the app decides where to go: the full logo and a spinner.
class BrandSplash extends StatelessWidget {
  const BrandSplash({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            'assets/images/logo.png',
            width: 220,
            semanticLabel: 'Kibasumba',
          ),
          const SizedBox(height: 32),
          const CircularProgressIndicator(),
        ],
      ),
    ),
  );
}
