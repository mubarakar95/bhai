import 'app_language.dart';

/// Words for paying on WhatsApp. They are apart from the other translations because the iPhone
/// app must not contain them, not even unused: see [isIPhoneApp].
const Map<AppLanguage, Map<String, String>> whatsAppPaymentTexts = {
  AppLanguage.malayalam: {
    'Hello Bhai App! 😊': 'ഹലോ ഭായ് ആപ്പ്! 😊',
    'I would like Premium for my rooms. 🏠': 'എന്റെ മുറികൾക്കായി പ്രീമിയം വേണം. 🏠',
    'Please tell me how to pay. Thank you! 🙏': 'പണം അടയ്ക്കേണ്ടത് എങ്ങനെയെന്ന് പറയാമോ? നന്ദി! 🙏',
    'Please send us a WhatsApp message on this number: {0}': 'ഈ നമ്പറിൽ ഞങ്ങൾക്ക് വാട്സാപ്പ് മെസേജ് അയയ്ക്കുക: {0}',
    'Choose a plan. WhatsApp opens with a message ready for you. Just press send. Premium starts after we get your payment.': 'ഒരു പ്ലാൻ തിരഞ്ഞെടുക്കുക. മെസേജ് തയ്യാറാക്കി വാട്സാപ്പ് തുറക്കും. അയയ്ക്കുക മാത്രം ചെയ്താൽ മതി. പണം കിട്ടിയ ശേഷം പ്രീമിയം തുടങ്ങും.',
    'Buy on WhatsApp': 'വാട്സാപ്പിൽ വാങ്ങുക',
    'Plan': 'പ്ലാൻ',
    'Price': 'വില',
    'Name': 'പേര്',
  },
  AppLanguage.hindi: {
    'Hello Bhai App! 😊': 'नमस्ते भाई ऐप! 😊',
    'I would like Premium for my rooms. 🏠': 'मुझे अपने कमरों के लिए प्रीमियम चाहिए। 🏠',
    'Please tell me how to pay. Thank you! 🙏': 'कृपया बताएं कि पेमेंट कैसे करना है। धन्यवाद! 🙏',
    'Please send us a WhatsApp message on this number: {0}': 'कृपया हमें इस नंबर पर व्हाट्सऐप मैसेज भेजें: {0}',
    'Choose a plan. WhatsApp opens with a message ready for you. Just press send. Premium starts after we get your payment.': 'एक प्लान चुनें। मैसेज तैयार करके व्हाट्सऐप खुलेगा। आपको बस भेजना है। पेमेंट मिलने के बाद प्रीमियम शुरू होगा।',
    'Buy on WhatsApp': 'व्हाट्सऐप पर खरीदें',
    'Plan': 'प्लान',
    'Price': 'कीमत',
    'Name': 'नाम',
  },
  AppLanguage.tamil: {
    'Hello Bhai App! 😊': 'வணக்கம் பாய் ஆப்! 😊',
    'I would like Premium for my rooms. 🏠': 'என் அறைகளுக்கு பிரீமியம் வேண்டும். 🏠',
    'Please tell me how to pay. Thank you! 🙏': 'எப்படிப் பணம் செலுத்துவது என்று சொல்லுங்கள். நன்றி! 🙏',
    'Please send us a WhatsApp message on this number: {0}': 'இந்த எண்ணுக்கு வாட்ஸ்அப் செய்தி அனுப்புங்கள்: {0}',
    'Choose a plan. WhatsApp opens with a message ready for you. Just press send. Premium starts after we get your payment.': 'ஒரு திட்டத்தைத் தேர்ந்தெடுங்கள். செய்தி தயாராக வாட்ஸ்அப் திறக்கும். அனுப்பினால் போதும். பணம் கிடைத்த பிறகு பிரீமியம் தொடங்கும்.',
    'Buy on WhatsApp': 'வாட்ஸ்அப்பில் வாங்குங்கள்',
    'Plan': 'திட்டம்',
    'Price': 'விலை',
    'Name': 'பெயர்',
  },
};
