# Two targets: "apk" builds the Android package, "web" serves the app in a
# browser.
FROM eclipse-temurin:17-jdk-noble AS apk

ENV ANDROID_HOME=/opt/android-sdk \
    FLUTTER_HOME=/opt/flutter
ENV PATH=$PATH:$FLUTTER_HOME/bin:$ANDROID_HOME/platform-tools

RUN apt-get update \
 && apt-get install -y --no-install-recommends curl git unzip xz-utils zip \
 && rm -rf /var/lib/apt/lists/*

# Android command line tools. Building this image accepts the Android SDK licences.
RUN curl -fsSL -o /tmp/tools.zip https://dl.google.com/android/repository/commandlinetools-linux-13114758_latest.zip \
 && mkdir -p $ANDROID_HOME/cmdline-tools \
 && unzip -q /tmp/tools.zip -d $ANDROID_HOME/cmdline-tools \
 && mv $ANDROID_HOME/cmdline-tools/cmdline-tools $ANDROID_HOME/cmdline-tools/latest \
 && rm /tmp/tools.zip \
 && yes | $ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager --licenses > /dev/null \
 && $ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager platform-tools > /dev/null

# The Flutter version the project was created with.
RUN git clone --depth 1 --branch 3.44.2 https://github.com/flutter/flutter.git $FLUTTER_HOME \
 && flutter config --no-analytics \
 && flutter precache --android

# Build from a copy so Linux paths never land in the Windows checkout.
WORKDIR /work
CMD ["sh", "-c", "cp -r /src/. /work && rm -f android/local.properties && flutter pub get && flutter build apk --release --dart-define=API_URL=$API_URL && cp build/app/outputs/flutter-apk/app-release.apk /out/kibasumba.apk && echo APK written to dist/kibasumba.apk"]

FROM apk AS web-build
ARG API_URL=http://127.0.0.1:8000
COPY . .
RUN flutter pub get \
 && flutter build web --release --pwa-strategy=none --no-web-resources-cdn --dart-define=API_URL=$API_URL

FROM nginx:alpine AS web
COPY --from=web-build /work/build/web /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf
