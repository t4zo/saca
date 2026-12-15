class HttpResponse<T> {
  T? response;
  Object? error;
  String? errorMessage;

  HttpResponse({this.response, this.error, this.errorMessage});
}
