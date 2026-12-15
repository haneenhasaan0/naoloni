import 'package:flutter/widgets.dart';

/// Root navigator key, so non-UI code (e.g. the Dio interceptor)
/// can navigate without a BuildContext.
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();
