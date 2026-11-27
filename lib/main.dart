import 'dart:async';

import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'config.dart';
import 'data/feed_filters.dart';
import 'data/repo.dart';
import 'data/repo_scope.dart';
import 'data/supabase_backend.dart';
import 'router.dart';
import 'services/push.dart';
import 'theme.dart';
import 'widgets/wide.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Web URLs look like /outings/o12 instead of /#/outings/o12.
  usePathUrlStrategy();

  final Repo repo;
  if (AppConfig.hasBackend) {
    // Connected: sign in with Google, data lives in Supabase.
    final backend = await SupabaseBackend.connect(
      url: AppConfig.supabaseUrl,
      publicKey: AppConfig.supabaseKey,
    );
    repo = Repo(backend: backend);
  } else {
    // Demo: no env.json, so everything is built-in data kept in memory.
    repo = Repo();
    if (AppConfig.startSignedIn) repo.signInAsDemoUser();
  }
  runApp(TagAlongApp(repo: repo));
}

class TagAlongApp extends StatefulWidget {
  const TagAlongApp({super.key, required this.repo});

  final Repo repo;

  @override
  State<TagAlongApp> createState() => _TagAlongAppState();
}

class _TagAlongAppState extends State<TagAlongApp> {
  late final GoRouter _router = createRouter(widget.repo);
  final _filters = FeedFilters();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Stop reloading while the app is off screen, and reload the moment it
    // comes back (see Repo.appHidden and Repo.appShown).
    _lifecycle = AppLifecycleListener(
      onHide: widget.repo.appHidden,
      onShow: widget.repo.appShown,
      onResume: widget.repo.appShown,
    );
    // If location was allowed on an earlier visit, use it from the start.
    // This never shows a prompt; that happens on "Nearest first".
    unawaited(widget.repo.useMyLocation(ask: false));
    // Phone notifications (Android). Tapping one opens its outing.
    unawaited(PushService.start(
      repo: widget.repo,
      openOuting: (id) => _router.push('/outings/$id'),
    ));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _router.dispose();
    _filters.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The website in a laptop-sized window uses the whole window. The phone
    // app, and the website in a narrow window, never do.
    final wide = Wide.of(context);
    return RepoScope(
      repo: widget.repo,
      child: FiltersScope(
        filters: _filters,
        child: MaterialApp.router(
          title: 'TagAlong',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(wide: wide),
          routerConfig: _router,
          // Phone width first: the screens sit in a centered column up to
          // 600 px wide, except when the website is wide.
          builder: (context, child) => ColoredBox(
            color: AppColors.background,
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: wide ? double.infinity : AppConfig.maxContentWidth,
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
