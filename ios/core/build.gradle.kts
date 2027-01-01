plugins { kotlin("multiplatform") version "2.4.21" }
repositories { maven("https://maven-central.storage-download.googleapis.com/maven2/"); mavenCentral() }

// Reuse the pure Kotlin portions without bringing the JVM audio and network stacks into Native.
val generated = layout.buildDirectory.dir("generated/wave")
val data = file("../../shared/src/app/bbmplay")
val extractCommon by tasks.registering {
    val sound = data.resolve("audio/Sound.kt")
    val music = data.resolve("data/FreeMusic.kt")
    inputs.files(sound, music)
    outputs.dir(generated)
    doLast {
        val presets = sound.readText().substringAfter("object Presets {").substringBefore("data class Remix")
        val licences = music.readText().substringAfter("object Licences {").substringBefore("object FreeAlbums").substringBeforeLast("}")
        require("equaliser" in presets && "fun name" in licences)
        generated.get().asFile.apply {
            mkdirs()
            resolve("Shared.kt").writeText("internal object Presets {\n$presets\n}\ninternal object Licences {\n$licences\n}")
        }
    }
}

kotlin {
    jvm()
    if (System.getProperty("os.name").startsWith("Mac")) {
        val simulator = if (System.getProperty("os.arch") == "x86_64") iosX64() else iosSimulatorArm64()
        listOf(iosArm64(), simulator).forEach {
            it.binaries.framework {
                baseName = "WaveCore"
                isStatic = true
            }
        }
    }
    sourceSets {
        commonMain { kotlin.srcDir(extractCommon) }
        commonTest.dependencies { implementation(kotlin("test")) }
    }
}
