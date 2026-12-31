"""Check the exported IPA itself, including platform (arm64 simulators also exist)."""
import pathlib
import plistlib
import struct
import sys
import zipfile


def device_binary(data):
    magic, cpu, _, kind, count, size, _, _ = struct.unpack_from("<8I", data)
    assert magic == 0xFEEDFACF and cpu == 0x100000C and kind in (2, 6)
    offset = 32
    platforms = []
    for _ in range(count):
        command, length = struct.unpack_from("<II", data, offset)
        assert length >= 8 and offset + length <= 32 + size <= len(data)
        if command == 0x32:
            platforms.append(struct.unpack_from("<I", data, offset + 8)[0])
        offset += length
    assert platforms == [2], "Expected iPhoneOS device"
    return kind


def verify(path):
    root = "Payload/OneWave.app/"
    with zipfile.ZipFile(path) as ipa:
        assert ipa.testzip() is None
        assert all(name.startswith("Payload/") and ".." not in pathlib.PurePosixPath(name).parts for name in ipa.namelist())
        info = plistlib.loads(ipa.read(root + "Info.plist"))
        assert info["CFBundleIdentifier"] == "org.onewave.community.ios"
        assert info["UIDeviceFamily"] == [1]
        assert "arm64" in info["UIRequiredDeviceCapabilities"]
        assert all(root + font in ipa.namelist() for font in info["UIAppFonts"])
        assert ipa.getinfo(root + "LICENCES.txt").file_size > 0
        assert info["CFBundlePackageType"] == "APPL"
        assert info["CFBundleSupportedPlatforms"] == ["iPhoneOS"]
        assert info["MinimumOSVersion"].split(".")[0] == "16"
        assert "audio" in info["UIBackgroundModes"]
        assert info["CFBundleIcons"]["CFBundlePrimaryIcon"]["CFBundleIconFiles"]
        assert ipa.getinfo(root + "Assets.car").file_size > 0
        assert ipa.getinfo(root + "Stations.tsv").file_size > 0
        exe = root + info["CFBundleExecutable"]
        assert (ipa.getinfo(exe).external_attr >> 16) & 0o111
        assert device_binary(ipa.read(exe)) == 2
        for name in ipa.namelist():
            if name.endswith(".framework/Info.plist"):
                framework = plistlib.loads(ipa.read(name))
                assert device_binary(ipa.read(name[:-10] + framework["CFBundleExecutable"])) == 6
            if name.endswith(".dylib"):
                assert device_binary(ipa.read(name)) == 6
        assert root + "embedded.mobileprovision" not in ipa.namelist()
        assert root + "_CodeSignature/CodeResources" not in ipa.namelist()
        print("Verified unsigned arm64 iPhoneOS app, icons, audio mode and embedded binaries")


if __name__ == "__main__":
    verify(sys.argv[1])
