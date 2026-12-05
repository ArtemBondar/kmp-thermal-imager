import org.jetbrains.kotlin.gradle.plugin.mpp.apple.XCFramework

plugins { kotlin("multiplatform") }

kotlin {
    jvm()
    val framework = XCFramework("ThermalShared")
    listOf(macosArm64(), iosArm64(), iosSimulatorArm64()).forEach { target ->
        target.binaries.framework {
            baseName = "ThermalShared"
            framework.add(this)
        }
    }
    sourceSets.commonTest.dependencies { implementation(kotlin("test")) }
}
