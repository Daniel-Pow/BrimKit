plugins {
  id("com.android.application"); id("org.jetbrains.kotlin.android"); id("org.jetbrains.kotlin.plugin.compose")
}
android {
  namespace = "org.danielpow.brimkit"
  compileSdk = 35
  defaultConfig { applicationId = "org.danielpow.brimkit"; minSdk = 29; targetSdk = 35; versionCode = 1; versionName = "1.0.0" }
  buildTypes {
    debug {
      applicationIdSuffix = ".debug"
      manifestPlaceholders["appLabel"] = "BrimKit (Debug)"
      signingConfig = null
    }
    release { signingConfig = null }
  }
  defaultConfig { manifestPlaceholders["appLabel"] = "BrimKit" }
  buildFeatures { compose = true }
  compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
  kotlinOptions { jvmTarget = "17" }
}
dependencies {
  implementation(platform("androidx.compose:compose-bom:2024.12.01"))
  implementation("androidx.compose.material3:material3")
  implementation("androidx.activity:activity-compose:1.9.3")
}
