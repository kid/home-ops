# The fleet's network client devices. Routers declare their own entry.
{ den, ... }:
{
  den.devices = {
    # Management
    capxr0 = {
      accessPoint = true;
      interfaces = [
        {
          network = "Management";
          hostNum = 10;
          mac = "48:a9:8a:cc:6d:62";
          # Tagged on ether1, the trunk from rb5009.
          tagged = true;
        }
      ];
    };
    capxr1 = {
      accessPoint = true;
      interfaces = [
        {
          network = "Management";
          hostNum = 11;
          mac = "48:a9:8a:ba:2a:6e";
          tagged = true;
        }
      ];
    };
    k3s-prd-1-ipmi = {
      interfaces = [
        {
          network = "Management";
          hostNum = den.devices.k3s-prd-1.oobHostNum;
          mac = "d0:50:99:f7:ee:15";
        }
      ];
    };

    # K3s
    k3s-prd-1 = {
      interfaces = [
        {
          network = "K3s";
          hostNum = 50;
          # X550 LAN2, through an S+RJ10 module in crs320 sfp-sfpplus2.
          mac = "d0:50:99:fe:51:b5";
        }
      ];
    };

    # Trusted
    bazzite = {
      interfaces = [
        {
          network = "Trusted";
          hostNum = 50;
          mac = "6a:1e:06:38:e9:f6";
          wifi = true;
        }
      ];
    };

    # IotLocal
    doorbell = {
      interfaces = [
        {
          network = "IotLocal";
          hostNum = 10;
          mac = "ec:71:db:26:a9:37";
        }
      ];
    };
    uzg-01 = {
      interfaces = [
        {
          network = "IotLocal";
          hostNum = 40;
          mac = "78:21:84:6d:37:63";
        }
      ];
    };
    sma-inverter = {
      interfaces = [
        {
          network = "IotLocal";
          hostNum = 41;
          # Ethernet MAC = ESP32 base MAC (68:fe:71:a7:bb:e4) + 3.
          mac = "68:fe:71:a7:bb:e7";
        }
      ];
    };
    "litters camera" = {
      interfaces = [
        {
          network = "IotLocal";
          hostNum = 11;
          mac = "e0:01:c7:e4:e0:f3";
          wifi = true;
        }
      ];
    };
    LGwebOSTV = {
      interfaces = [
        {
          network = "IotLocal";
          hostNum = 20;
          mac = "f0:86:20:10:84:18";
          wifi = true;
        }
      ];
    };
    denon = {
      interfaces = [
        {
          network = "IotLocal";
          hostNum = 21;
          mac = "8c:a9:6f:33:3e:2c";
          wifi = true;
        }
      ];
    };
    "Somfy Box" = {
      interfaces = [
        {
          network = "IotLocal";
          hostNum = 30;
          mac = "88:12:ac:04:36:44";
          wifi = true;
        }
      ];
    };

    # IotInternet
    coreelec = {
      interfaces = [
        {
          network = "IotInternet";
          hostNum = 20;
          mac = "40:fd:f3:6c:c0:ba";
          wifi = true;
        }
      ];
    };
    shield = {
      interfaces = [
        {
          network = "IotInternet";
          hostNum = 21;
          mac = "48:b0:2d:18:ec:cd";
          wifi = true;
        }
      ];
    };
    roborock-vacuum-a38 = {
      interfaces = [
        {
          network = "IotInternet";
          hostNum = 30;
          mac = "b0:4a:39:98:1c:cb";
          wifi = true;
        }
      ];
    };
    dreame_vacuum_r2465a = {
      interfaces = [
        {
          network = "IotInternet";
          hostNum = 31;
          mac = "70:c9:32:4e:21:7d";
          wifi = true;
        }
      ];
    };

    # Guest
    mbp = {
      interfaces = [
        {
          network = "Guest";
          hostNum = 50;
          mac = "ae:60:59:b8:1a:a9";
          wifi = true;
        }
      ];
    };
  };
}
