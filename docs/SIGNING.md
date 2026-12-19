# مفتاح توقيع ثابت للـAPK

## ليه محتاجينه

- الـAPK الحالي موقّع بمفتاح debug بيتولّد جديد في كل بناء، فبصمة SHA-1 بتتغير كل مرة.
- Firebase Phone Auth بيحتاج SHA-1 ثابتة ومضافة على مشروع فايربيز، وإلا الرسايل بتفشل.
- التحديثات المستقبلية لازم تتوقّع بنفس المفتاح، وإلا أندرويد بيرفض التحديث فوق نسخة قديمة.

## اللي بيتعمل مرة واحدة

1. توليد keystore على جهاز آمن (مش في الريبو العام):

```bash
keytool -genkeypair -v -keystore mashwar-release.jks -storetype JKS \
  -keyalg RSA -keysize 2048 -validity 10000 -alias mashwar \
  -dname "CN=Mashwar, OU=Mashwar, O=Mashwar, L=Sidi Salem, ST=Kafr El-Sheikh, C=EG"
```

2. تحويله لـbase64 ووضعه في GitHub Secrets باسم `KEYSTORE_BASE64`، ومعاه:
   - `KEYSTORE_PASSWORD`
   - `KEY_ALIAS` = mashwar
   - `KEY_PASSWORD`

3. في ملف البناء: نفك الـkeystore من السر، ونعمل `android/key.properties`، ونعدّل `android/app/build.gradle` يستخدم `signingConfigs.release`.

4. نطلّع بصمة SHA-1 من الـkeystore ونضيفها في Firebase:

```bash
keytool -list -v -keystore mashwar-release.jks -alias mashwar | grep SHA1
```

## الحالة

- المفتاح لسه مش متولّد ومش متفعّل، ومحتاج موافقة محمود قبل ما نضيف أي سر على الريبو.
- لحد ساعتها البناء بيكمل بمفتاح debug (مناسب للتجربة بس).
