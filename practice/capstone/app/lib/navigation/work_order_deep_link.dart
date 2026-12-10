class WorkOrderDeepLink {
  const WorkOrderDeepLink._(this.workOrderId);

  final String workOrderId;

  static WorkOrderDeepLink? parseInitialRoute(String route) {
    if (route.isEmpty || route == '/') return null;
    final Uri uri;
    try {
      uri = Uri.parse(route);
    } on FormatException {
      return null;
    }

    final List<String> segments;
    if (uri.hasScheme) {
      if (uri.scheme != 'fieldops' ||
          uri.hasAuthority ||
          uri.hasQuery ||
          uri.hasFragment ||
          uri.userInfo.isNotEmpty) {
        return null;
      }
      segments = uri.pathSegments;
    } else {
      if (!route.startsWith('/') ||
          route.startsWith('//') ||
          uri.hasQuery ||
          uri.hasFragment ||
          uri.hasAuthority) {
        return null;
      }
      segments = uri.pathSegments;
    }

    if (segments.length != 2 || segments.first != 'work-orders') return null;
    final id = segments.last;
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]{0,79}$').hasMatch(id)) {
      return null;
    }
    return WorkOrderDeepLink._(id);
  }
}
