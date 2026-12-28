# make apk (v1.0.2)

تطبيق أندرويد مبني بـ **Flutter (Material 3)** بثيم داكن باللون **الأحمر** لإدارة مشاريع GitHub، رفع ملفات ZIP وفك ضغطها تلقائياً داخل المستودع، متابعة وتشغيل **GitHub Actions**، وتنزيل وتثبيت ملفات الـ APK مباشرة.

## الجديد في v1.0.2
- إصلاح صيغة ملف `.github/workflows/build.yml` باستخدام سكربتات Python منفصلة عبر `heredoc` لتفادي خطأ YAML Syntax Error أثناء البناء على GitHub Actions.
- تحسين تطبيق `signingConfigs` الثابت (`makeapk-release.jks`) باستخدام `regex` لضمان توافقه مع Flutter 3.24.5.
