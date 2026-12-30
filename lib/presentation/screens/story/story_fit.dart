import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Shows [child] smaller when it is too high, but always over the full width:
/// long texts break anew instead of becoming a narrow column.
class StoryFit extends SingleChildRenderObjectWidget {
  const StoryFit({super.key, required this.alignment, required Widget super.child});

  /// -1 = top, 0 = centre, 1 = bottom
  final double alignment;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderStoryFit(alignment);

  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) =>
      (renderObject as _RenderStoryFit).alignment = alignment;
}

class _RenderStoryFit extends RenderProxyBox {
  _RenderStoryFit(this._alignment);

  static const _maxWidth = 460.0;

  double _alignment;
  double _scale = 1;
  double _top = 0;

  set alignment(double value) {
    if (value == _alignment) return;
    _alignment = value;
    markNeedsLayout();
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void performLayout() {
    size = constraints.biggest;
    final width = math.min(size.width, _maxWidth);
    for (_scale = 1.0; ; _scale -= 0.06) {
      child!.layout(BoxConstraints.tightFor(width: width / _scale), parentUsesSize: true);
      if (child!.size.height * _scale <= size.height || _scale < 0.3) break;
    }
    _top = math.max(0, size.height - child!.size.height * _scale) * (_alignment + 1) / 2;
  }

  Matrix4 get _transform => Matrix4.diagonal3Values(_scale, _scale, 1)..setTranslationRaw(0, _top, 0);

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) => transform.multiply(_transform);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => result.addWithPaintTransform(
        transform: _transform,
        position: position,
        hitTest: (result, position) => child!.hitTest(result, position: position),
      );

  @override
  void paint(PaintingContext context, Offset offset) {
    layer = context.pushTransform(needsCompositing, offset, _transform, super.paint,
        oldLayer: layer as TransformLayer?);
  }
}
