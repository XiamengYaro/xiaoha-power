import 'package:flutter/material.dart';

class FlatTabItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;

  const FlatTabItem({
    required this.icon,
    required this.label,
    IconData? activeIcon,
  }) : activeIcon = activeIcon ?? icon;
}

/// Lightweight, shader-free replacement for the liquid-glass dock.
/// Uses one flat surface and an [AnimatedPositioned] selection pill.
class FlatTabBar extends StatefulWidget {
  final List<FlatTabItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  const FlatTabBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  @override
  State<FlatTabBar> createState() => _FlatTabBarState();
}

class _FlatTabBarState extends State<FlatTabBar> {
  bool _dragging = false;
  double _dragStartPos = 0;
  double _dragAccumDx = 0;
  double? _dragPos;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final pos =
        (_dragging ? _dragPos : widget.selectedIndex.toDouble())?.clamp(
          0.0,
          (widget.items.length - 1).toDouble(),
        ) ??
        widget.selectedIndex.toDouble();
    final activeIndex = pos.round().clamp(0, widget.items.length - 1);

    return Padding(
      padding: EdgeInsets.fromLTRB(18, 0, 18, bottomInset + 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final barW = constraints.maxWidth;
          final slotW = barW / widget.items.length;
          const barH = 58.0;
          final pillW = (slotW - 10).clamp(54.0, 96.0);

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              final index = (d.localPosition.dx / slotW).floor().clamp(
                0,
                widget.items.length - 1,
              );
              widget.onSelected(index);
            },
            onHorizontalDragStart: (_) {
              setState(() {
                _dragging = true;
                _dragStartPos = widget.selectedIndex.toDouble();
                _dragAccumDx = 0;
                _dragPos = _dragStartPos;
              });
            },
            onHorizontalDragUpdate: (d) {
              _dragAccumDx += d.delta.dx;
              setState(() {
                _dragPos = (_dragStartPos + _dragAccumDx / slotW).clamp(
                  0.0,
                  (widget.items.length - 1).toDouble(),
                );
              });
            },
            onHorizontalDragEnd: (d) {
              final current = _dragPos ?? _dragStartPos;
              var target = current.round();
              final velocity = d.primaryVelocity ?? 0;
              if (velocity > 500 && target < widget.items.length - 1) {
                target++;
              } else if (velocity < -500 && target > 0) {
                target--;
              }
              target = target.clamp(0, widget.items.length - 1);
              setState(() {
                _dragging = false;
                _dragPos = null;
              });
              if (target != widget.selectedIndex) {
                widget.onSelected(target);
              }
            },
            onHorizontalDragCancel: () {
              setState(() {
                _dragging = false;
                _dragPos = null;
              });
            },
            child: SizedBox(
              height: barH,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFB),
                  borderRadius: BorderRadius.circular(barH / 2),
                  border: Border.all(color: const Color(0xFFDCE5E8)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    AnimatedPositioned(
                      duration: _dragging
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      left: pos * slotW + slotW / 2 - pillW / 2,
                      top: 4,
                      width: pillW,
                      height: barH - 8,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xFFDDF2EC),
                          borderRadius: BorderRadius.circular(barH),
                          border: Border.all(
                            color: const Color(0xFFBDE3D9),
                            width: 1,
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: List.generate(widget.items.length, (i) {
                        final item = widget.items[i];
                        final active = i == activeIndex;
                        final color = active
                            ? const Color(0xFF0D9488)
                            : const Color(0xFF4E545C);
                        return Expanded(
                          child: SizedBox(
                            height: barH,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  active ? item.activeIcon : item.icon,
                                  size: 22,
                                  color: color,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.label,
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 11,
                                    height: 1.0,
                                    fontWeight: active
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: color,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
