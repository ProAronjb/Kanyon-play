plugins {
    alias(libs.plugins.kotlin.multiplatform)
}

// Lightweight Kotlin/Native static framework exposing Kanyon Play's shared `core/` pipelines
// directly to the native SwiftUI iOS app (zero Compose Multiplatform, Skia, or Metal UI overhead).
kotlin {
    listOf(iosArm64(), iosSimulatorArm64()).forEach { iosTarget ->
        iosTarget.binaries.framework {
            baseName = "KanyonCore"
            isStatic = true
            freeCompilerArgs += listOf(
                "-Xbinary=bundleId=com.kanyonsix.play",
                "-linker-option", "-weak_framework",
                "-linker-option", "AVRouting",
                "-linker-option", "-weak_framework",
                "-linker-option", "Network",
                "-linker-option", "-weak_framework",
                "-linker-option", "DeviceDiscoveryExtension",
            )
        }
    }

    sourceSets {
        iosMain.dependencies {
            implementation(projects.common)
            implementation(projects.domain)
            implementation(projects.data)
            implementation(libs.koin.core)
        }
    }
}
