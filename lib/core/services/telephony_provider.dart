// Developed by @Ramana Code Softwares

enum TelephonyProvider {
  normalSim,
  exotel,
  myOperator,
  knowlarity,
  ozonetel,
  customWebhook,
}

extension TelephonyProviderX on TelephonyProvider {
  String get value {
    switch (this) {
      case TelephonyProvider.normalSim:
        return 'normal_sim';
      case TelephonyProvider.exotel:
        return 'exotel';
      case TelephonyProvider.myOperator:
        return 'myoperator';
      case TelephonyProvider.knowlarity:
        return 'knowlarity';
      case TelephonyProvider.ozonetel:
        return 'ozonetel';
      case TelephonyProvider.customWebhook:
        return 'custom_webhook';
    }
  }

  String get label {
    switch (this) {
      case TelephonyProvider.normalSim:
        return 'Normal SIM / Office Android Phone';
      case TelephonyProvider.exotel:
        return 'Exotel';
      case TelephonyProvider.myOperator:
        return 'MyOperator';
      case TelephonyProvider.knowlarity:
        return 'Knowlarity';
      case TelephonyProvider.ozonetel:
        return 'Ozonetel';
      case TelephonyProvider.customWebhook:
        return 'Custom Webhook / Other Provider';
    }
  }

  String get description {
    switch (this) {
      case TelephonyProvider.normalSim:
        return 'Uses the school Android phone SIM for calls and SMS.';
      case TelephonyProvider.exotel:
        return 'Cloud calls + webhook + server-side SMS API.';
      case TelephonyProvider.myOperator:
        return 'Cloud calls + call-end webhook + after-call SMS.';
      case TelephonyProvider.knowlarity:
        return 'Cloud telephony through the configured webhook/API.';
      case TelephonyProvider.ozonetel:
        return 'Cloud telephony through the configured webhook/API.';
      case TelephonyProvider.customWebhook:
        return 'Any provider that can send call events to the DrivePro webhook.';
    }
  }

  static TelephonyProvider fromValue(String value) {
    switch (value) {
      case 'exotel':
        return TelephonyProvider.exotel;
      case 'myoperator':
        return TelephonyProvider.myOperator;
      case 'knowlarity':
        return TelephonyProvider.knowlarity;
      case 'ozonetel':
        return TelephonyProvider.ozonetel;
      case 'custom_webhook':
        return TelephonyProvider.customWebhook;
      default:
        return TelephonyProvider.normalSim;
    }
  }
}
