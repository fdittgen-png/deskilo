// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4906 -- where the app has no serial port (the web): no board is reached over a cable here.
import 'usb_link_relay.dart' show UsbLinkConnect;
import 'usb_serial.dart';

UsbSerialPorts? usbSerialPorts() => null;

UsbLinkConnect? usbLinkConnect() => null;
