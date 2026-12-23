enum LoadStatus {
  idle,
  loading,
  success,
  empty,
  error,
  refreshing,
  loadingMore,
}

extension LoadStatusX on LoadStatus {
  bool get isBusy =>
      this == LoadStatus.loading || this == LoadStatus.refreshing || this == LoadStatus.loadingMore;

  bool get keepsContent =>
      this == LoadStatus.success ||
      this == LoadStatus.refreshing ||
      this == LoadStatus.loadingMore ||
      this == LoadStatus.empty;
}
