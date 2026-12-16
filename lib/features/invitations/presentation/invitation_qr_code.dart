import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

/// A QR code of the invitation link (FR-18, AC-05.2).
///
/// The `qr` package turns [data] into a grid of dark and light squares
/// ("modules"); [_QrPainter] draws that grid. The code is always black on
/// white with a light border (the "quiet zone"), also in dark mode, because
/// phone cameras read that most reliably.
class InvitationQrCode extends StatelessWidget {
  /// Creates a QR code of [data], [size] logical pixels wide.
  const InvitationQrCode({
    super.key,
    required this.data,
    required this.semanticLabel,
    this.size = 240,
  });

  /// The text to encode: the invitation link.
  final String data;

  /// What a screen reader says for the image (NFR-15).
  final String semanticLabel;

  /// Width and height of the code, without the quiet zone.
  final double size;

  @override
  Widget build(BuildContext context) {
    // Error correction level M recovers up to about 15% of a damaged code.
    final code = QrCode.fromData(
      data: data,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    return Semantics(
      label: semanticLabel,
      image: true,
      child: Container(
        color: Colors.white,
        padding: const EdgeInsets.all(16),
        child: SizedBox.square(
          dimension: size,
          child: CustomPaint(painter: _QrPainter(QrImage(code))),
        ),
      ),
    );
  }
}

/// Paints each dark module of [image] as a black square.
class _QrPainter extends CustomPainter {
  _QrPainter(this.image);

  final QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    final count = image.moduleCount;
    final cell = size.shortestSide / count;
    final paint = Paint()..color = Colors.black;
    for (var row = 0; row < count; row++) {
      for (var column = 0; column < count; column++) {
        if (image.isDark(row, column)) {
          canvas.drawRect(
            Rect.fromLTWH(column * cell, row * cell, cell, cell),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter oldDelegate) => oldDelegate.image != image;
}
