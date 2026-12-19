/// What a shared line contains besides the value and its unit (US-6).
class ShareOptions {
  final bool includeName;
  final bool includeScale;
  final bool includeDateTime;

  const ShareOptions({this.includeName = true, this.includeScale = true, this.includeDateTime = true});

  ShareOptions copyWith({bool? includeName, bool? includeScale, bool? includeDateTime}) => ShareOptions(
        includeName: includeName ?? this.includeName,
        includeScale: includeScale ?? this.includeScale,
        includeDateTime: includeDateTime ?? this.includeDateTime,
      );
}
