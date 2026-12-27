import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/theme.dart';

/// The advocate twin of [AppScaffold]: one app bar and a fixed four-tab bottom
/// bar shared by the advocate's root surfaces.
///
/// Review item 1047: the dashboard carried a back arrow that fell through to
/// the client home path, where the role guard bounced an advocate straight back
/// to the dashboard - a button wired to nowhere. Every tab here is a root
/// destination reached with `context.go`, so there is nothing to pop and no
/// back arrow is shown anywhere in the shell: the advocate's landing page is
/// the dashboard, and the hierarchy below it is flat on purpose.
class AdvocateScaffold extends StatelessWidget {
  final Widget child;
  final int currentIndex;
  final String title;

  /// Screen-specific shortcuts, such as a refresh. Navigation lives in the
  /// bottom bar, so the app bar itself carries no destination icons.
  final List<Widget> actions;

  const AdvocateScaffold({
    super.key,
    required this.child,
    required this.currentIndex,
    required this.title,
    this.actions = const [],
  });

  void _onItemTapped(BuildContext context, int index) {
    switch (index) {
      case 0:
        context.go('/advocate/dashboard');
        break;
      case 1:
        context.go('/advocate/consultations');
        break;
      case 2:
        context.go('/my-application');
        break;
      case 3:
        context.go('/profile');
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        backgroundColor: AppTheme.saffron,
        foregroundColor: Colors.white,
        // Belt and braces with the router: a tab is a root destination, so no
        // arrow is ever implied here.
        automaticallyImplyLeading: false,
        actions: actions,
      ),
      body: child,
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: currentIndex,
        onTap: (index) => _onItemTapped(context, index),
        type: BottomNavigationBarType.fixed,
        selectedItemColor: AppTheme.saffron,
        unselectedItemColor: Colors.grey,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.calendar_today),
            label: 'Consultations',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.assignment),
            label: 'Application',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.account_circle),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}