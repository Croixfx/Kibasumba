import 'package:flutter/material.dart';

/// Shared look of the login, sign-up and code screens, taken from
/// templates/Login page ui design.jpg (sign-up) and templates/login.png
/// (login): a white header with the logo, a charcoal panel, a pill toggle,
/// underlined fields and a white pill button.
///
/// The two states mirror each other and animate into one another:
///  - sign-up / code: the panel runs to the bottom of the screen; the rounded
///    corners are the header's bottom-left and the panel's top-right.
///  - login ([floating]): the panel becomes a card with rounded bottom
///    corners, the rounded corners flip (header bottom-right, panel top-left)
///    and a white strip below holds the [footer].
const kAuthDark = Color(0xFF231F20);

const double _corner = 56;
const double _cardCorner = 40;
const double _footerHeight = 64;

class AuthShell extends StatelessWidget {
  final Widget child;

  /// Shows a back arrow in the header when set.
  final VoidCallback? onBack;

  /// The login look: a floating card with [footer] on the white strip below.
  final bool floating;
  final Widget? footer;

  const AuthShell({
    super.key,
    required this.child,
    this.onBack,
    this.floating = false,
    this.footer,
  });

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final stripHeight = _footerHeight + bottomInset;

    return Scaffold(
      backgroundColor: kAuthDark,
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Little room (keyboard open, landscape, very small phone): give
          // the logo less, so the fields keep most of the screen.
          final compact = constraints.maxHeight < 560;
          final headerHeight = compact
              ? 104.0
              : (constraints.maxHeight * 0.22).clamp(150.0, 220.0).roundToDouble();
          // 0 = sign-up shape, 1 = login shape; animates when [floating] flips.
          return TweenAnimationBuilder<double>(
            tween: Tween(end: floating ? 1.0 : 0.0),
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeInOut,
            builder: (context, t, _) {
              // One scrolling page: nothing is pinned over anything else, so
              // the keyboard can never squeeze or cover part of the design.
              // On a tall screen the panel stretches to fill it.
              return CustomScrollView(
                physics: const ClampingScrollPhysics(),
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: headerHeight,
                          child: _header(t, compact),
                        ),
                        Expanded(
                          child: _panel(t, compact, constraints.maxWidth),
                        ),
                        // Gone entirely in the sign-up shape, so it cannot be
                        // tapped invisibly.
                        if (footer != null && t > 0)
                          SizedBox(
                            height: stripHeight * t,
                            child: _strip(t, stripHeight),
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  /// White with the logo; the dark page shows through its rounded corner.
  Widget _header(double t, bool compact) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(_corner * (1 - t)),
          bottomRight: Radius.circular(_corner * t),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Positioned.fill(child: _Logo(compact: compact)),
            if (onBack != null)
              Align(
                alignment: Alignment.topLeft,
                child: IconButton(
                  icon: const Icon(Icons.arrow_back),
                  color: Colors.black87,
                  tooltip: 'Subira inyuma',
                  onPressed: onBack,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The charcoal panel, on white so its rounded corners read.
  Widget _panel(double t, bool compact, double width) {
    // At most 420 wide, centred. Done with padding because the page's height
    // is measured before layout, and a max-width box would not narrow that
    // measurement (wrapped text then overflows on wide screens).
    final side = width > 468 ? (width - 420) / 2 : 24.0;
    return ColoredBox(
      color: Colors.white,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: kAuthDark,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(_corner * t),
            topRight: Radius.circular(_corner * (1 - t)),
            bottomLeft: Radius.circular(_cardCorner * t),
            bottomRight: Radius.circular(_cardCorner * t),
          ),
        ),
        child: SafeArea(
          top: false,
          bottom: !floating,
          child: Padding(
            padding: EdgeInsets.fromLTRB(side, compact ? 24 : 36, side, 32),
            child: child,
          ),
        ),
      ),
    );
  }

  /// The white strip below the login card, sliding away as it shrinks.
  Widget _strip(double t, double height) {
    return ColoredBox(
      color: Colors.white,
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: height,
          maxHeight: height,
          child: IgnorePointer(
            ignoring: !floating,
            child: Opacity(
              opacity: t,
              child: SafeArea(
                top: false,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 32),
                    child: footer,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The Kibasumba logo, scaled to fit the header (templates/ holds the
/// original artwork it was cut from).
class _Logo extends StatelessWidget {
  final bool compact;

  const _Logo({required this.compact});

  @override
  Widget build(BuildContext context) {
    return Padding(
      // Room at the bottom for the header's rounded corner.
      padding: compact
          ? const EdgeInsets.fromLTRB(64, 6, 64, 10)
          : const EdgeInsets.fromLTRB(48, 12, 48, 28),
      child: const Image(
        image: AssetImage('assets/images/logo.png'),
        fit: BoxFit.contain,
        semanticLabel: 'Kibasumba',
      ),
    );
  }
}

/// Fields and the toggle sit slightly inside the panel; the button does not,
/// so it reads a little wider than the fields (as in the template).
class AuthInset extends StatelessWidget {
  final Widget child;

  const AuthInset({super.key, required this.child});

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: child);
}

/// The pill toggle ("Injira" | "Fungura konti").
class AuthTabs extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  const AuthTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: const Color(0xFF6B6B6B),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == selected
                        ? const Color(0xFFDADADA)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Text(
                    labels[i],
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight:
                          i == selected ? FontWeight.w700 : FontWeight.w400,
                      color: i == selected
                          ? kAuthDark
                          : const Color(0xFFE6E6E6),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// An underlined field with a bold white label. [password] adds a
/// show/hide eye.
class AuthField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final TextInputType? keyboardType;
  final bool password;
  final bool centered;
  final int? maxLength;
  final double fontSize;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;

  const AuthField({
    super.key,
    required this.controller,
    this.focusNode,
    required this.label,
    this.hint,
    this.keyboardType,
    this.password = false,
    this.centered = false,
    this.maxLength,
    this.fontSize = 18,
    this.onSubmitted,
  });

  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    const labelStyle = TextStyle(
      color: Colors.white,
      fontWeight: FontWeight.w600,
      fontSize: 16,
    );
    return TextField(
      controller: widget.controller,
      focusNode: widget.focusNode,
      scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 76),
      keyboardType: widget.keyboardType,
      obscureText: widget.password && _hidden,
      maxLength: widget.maxLength,
      textAlign: widget.centered ? TextAlign.center : TextAlign.start,
      cursorColor: Colors.white,
      style: TextStyle(color: Colors.white, fontSize: widget.fontSize),
      onSubmitted: widget.onSubmitted,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        counterText: '',
        labelStyle: labelStyle,
        floatingLabelStyle: labelStyle,
        floatingLabelAlignment: widget.centered
            ? FloatingLabelAlignment.center
            : FloatingLabelAlignment.start,
        hintStyle: const TextStyle(color: Colors.white38),
        enabledBorder: const UnderlineInputBorder(
          borderSide: BorderSide(color: Colors.white24),
        ),
        focusedBorder: const UnderlineInputBorder(
          borderSide: BorderSide(color: Colors.white),
        ),
        suffixIcon: widget.password
            ? IconButton(
                icon: Icon(
                  _hidden ? Icons.visibility_off : Icons.visibility,
                  color: Colors.white54,
                ),
                tooltip: _hidden ? 'Erekana' : 'Hisha',
                onPressed: () => setState(() => _hidden = !_hidden),
              )
            : null,
      ),
    );
  }
}

/// The white pill button; shows a spinner while [loading].
class AuthButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback? onPressed;

  const AuthButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: loading ? null : onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        disabledBackgroundColor: Colors.white70,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
      child: loading
          ? const SizedBox(
              height: 24,
              width: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(label),
    );
  }
}

/// Error line in a colour that reads on the dark panel.
class AuthError extends StatelessWidget {
  final String message;

  const AuthError(this.message, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Text(
        message,
        style: const TextStyle(color: Color(0xFFFF8A80), fontSize: 16),
      ),
    );
  }
}

/// "Remember me" on the white strip under the login card.
class RememberMe extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const RememberMe({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Guma winjiye',
          style: TextStyle(
            color: kAuthDark,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 8),
        Switch(
          value: value,
          onChanged: onChanged,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          activeTrackColor: Theme.of(context).colorScheme.primary,
          inactiveTrackColor: Colors.white,
          inactiveThumbColor: kAuthDark,
          trackOutlineColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? Colors.transparent
                : kAuthDark,
          ),
        ),
      ],
    );
  }
}
