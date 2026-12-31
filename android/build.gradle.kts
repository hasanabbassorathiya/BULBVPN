import com.android.build.gradle.LibraryExtension
import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import org.jetbrains.kotlin.gradle.tasks.KotlinCompile

allprojects {
    repositories {
        // Prefer locally published artifacts. On filtered networks
        // dl.google.com can be unreachable while a dependency (appcompat,
        // required by a Flutter plugin) is missing from the Gradle cache.
        mavenLocal()
        google()
        mavenCentral()
        // ics-openvpn AAR shipped inside openvpn_dart (network.mysterium.openvpn:icsopenvpn).
        val openVpnAndroid = rootProject.findProject(":openvpn_dart")?.projectDir
        if (openVpnAndroid != null) {
            maven { url = uri(openVpnAndroid.resolve("localmaven")) }
        }
    }
}

// Flutter reads its artifacts from <project>/build. Keep every Gradle module
// writing there too; without this the APK lands in android/app/build and
// `flutter run` reports that no APK was produced.
val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}

subprojects {
    afterEvaluate {
        extensions.findByType(LibraryExtension::class.java)?.apply {
            if ((compileSdk ?: 0) < 36) {
                compileSdk = 36
            }
            // Align JVM target across all library plugins so Kotlin tasks
            // compiled at 17 don't mismatch Java compile tasks pinned to 11/1.8.
            compileOptions {
                sourceCompatibility = JavaVersion.VERSION_17
                targetCompatibility = JavaVersion.VERSION_17
            }
        }
        tasks.withType<KotlinCompile>().configureEach {
            compilerOptions {
                jvmTarget.set(JvmTarget.JVM_17)
            }
        }
    }
    tasks.matching { it.name == "extractDebugAnnotations" }.configureEach {
        enabled = true
    }
}
