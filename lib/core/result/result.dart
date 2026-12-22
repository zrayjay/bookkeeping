import '../error/app_failure.dart';

sealed class Result<T> {
  const Result();

  bool get isSuccess => this is Success<T>;
  bool get isFailure => this is Failure<T>;

  T get requireValue {
    final self = this;
    if (self is Success<T>) {
      return self.value;
    }
    throw (this as Failure<T>).failure;
  }

  AppFailure get failure {
    final self = this;
    if (self is Failure<T>) {
      return self.failure;
    }
    throw StateError('Result is not a failure');
  }

  R fold<R>(R Function(T value) onSuccess, R Function(AppFailure failure) onFailure) {
    final self = this;
    if (self is Success<T>) {
      return onSuccess(self.value);
    }
    return onFailure((self as Failure<T>).failure);
  }
}

class Success<T> extends Result<T> {
  const Success(this.value);
  final T value;
}

class Failure<T> extends Result<T> {
  const Failure(this.failure);
  @override
  final AppFailure failure;
}
