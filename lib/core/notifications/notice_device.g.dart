// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'notice_device.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The device this build runs on. The only place that decides it; a test sets it here.

@ProviderFor(noticeDevice)
final noticeDeviceProvider = NoticeDeviceProvider._();

/// The device this build runs on. The only place that decides it; a test sets it here.

final class NoticeDeviceProvider
    extends $FunctionalProvider<NoticeDevice, NoticeDevice, NoticeDevice>
    with $Provider<NoticeDevice> {
  /// The device this build runs on. The only place that decides it; a test sets it here.
  NoticeDeviceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'noticeDeviceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$noticeDeviceHash();

  @$internal
  @override
  $ProviderElement<NoticeDevice> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  NoticeDevice create(Ref ref) {
    return noticeDevice(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(NoticeDevice value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<NoticeDevice>(value),
    );
  }
}

String _$noticeDeviceHash() => r'f53480b54c8cf5445cfd55ea43c583dfef896e86';
