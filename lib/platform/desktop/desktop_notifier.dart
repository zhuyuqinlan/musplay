import 'dart:io';

/// 桌面系统通知：Linux 使用 `notify-send`，Windows 使用 PowerShell Toast。
///
/// 通知为尽力而为，环境缺少通知服务时静默忽略，不影响播放。
class DesktopNotifier {
  DesktopNotifier._();

  static Future<void> show({
    required String title,
    required String body,
  }) async {
    try {
      if (Platform.isLinux) {
        await Process.run('notify-send', [
          '--app-name=Musplay',
          '--icon=musplay',
          title,
          body,
        ]);
      } else if (Platform.isWindows) {
        const script = r'''
try {
  $title = [System.Security.SecurityElement]::Escape($env:MUSPLAY_NOTIFY_TITLE)
  $body = [System.Security.SecurityElement]::Escape($env:MUSPLAY_NOTIFY_BODY)
  [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] > $null
  [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] > $null
  $template = '<toast><visual><binding template="ToastGeneric"><text>' + $title + '</text><text>' + $body + '</text></binding></visual></toast>' 
  $xml = New-Object Windows.Data.Xml.Dom.XmlDocument
  $xml.LoadXml($template)
  $toast = [Windows.UI.Notifications.ToastNotification]::new($xml)
  [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier("Musplay").Show($toast)
} catch { }
''';
        await Process.run(
          'powershell',
          ['-NoProfile', '-NonInteractive', '-Command', script],
          environment: {
            'MUSPLAY_NOTIFY_TITLE': title,
            'MUSPLAY_NOTIFY_BODY': body,
          },
        );
      }
    } catch (_) {
      // 通知失败不影响播放
    }
  }
}
