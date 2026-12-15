// A native, statically linked launcher. Only Windows system DLLs are required.
#include <windows.h>
#include <compressapi.h>
#include <bcrypt.h>
#include <shlobj.h>
#include <algorithm>
#include <cstdint>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <stdexcept>
#include <string>
#include <vector>

namespace fs = std::filesystem;
using Bytes = std::vector<unsigned char>;
void require(bool ok, const char* message) {
  if (!ok) throw std::runtime_error(message);
}
void append(Bytes& bytes, const void* data, size_t size) {
  const auto* start = static_cast<const unsigned char*>(data);
  bytes.insert(bytes.end(), start, start + size);
}
template<class T> void append(Bytes& bytes, T value) {
  append(bytes, &value, sizeof(value));
}
template<class T> T read(const Bytes& bytes, size_t& position) {
  require(position <= bytes.size() && sizeof(T) <= bytes.size() - position,
          "Incomplete payload header.");
  T result;
  memcpy(&result, bytes.data() + position, sizeof(T));
  position += sizeof(T);
  return result;
}

#ifdef HIVECAST_PACKER
int wmain(int argc, wchar_t** argv) {
  try {
    require(argc == 3, "Usage: payload_packer <Release directory> <output>");
    fs::path root = fs::canonical(argv[1]);
    std::vector<fs::path> files;
    for (const auto& entry : fs::recursive_directory_iterator(root)) {
      require(!entry.is_symlink(), "Payload may not contain symbolic links.");
      if (entry.is_regular_file()) files.push_back(entry.path());
    }
    std::sort(files.begin(), files.end());
    Bytes raw;
    append<uint32_t>(raw, static_cast<uint32_t>(files.size()));
    for (const auto& file : files) {
      const auto name = fs::relative(file, root).generic_u8string();
      const auto size = fs::file_size(file);
      append<uint32_t>(raw, static_cast<uint32_t>(name.size()));
      append<uint64_t>(raw, size);
      append(raw, name.data(), name.size());
      const auto offset = raw.size();
      raw.resize(offset + static_cast<size_t>(size));
      std::ifstream input(file, std::ios::binary);
      input.read(reinterpret_cast<char*>(raw.data() + offset), size);
      require(bool(input), "Cannot read payload file.");
    }
    COMPRESSOR_HANDLE compressor = nullptr;
    require(CreateCompressor(COMPRESS_ALGORITHM_MSZIP, nullptr, &compressor),
            "Cannot create compressor.");
    SIZE_T size = 0;
    Compress(compressor, raw.data(), raw.size(), nullptr, 0, &size);
    Bytes compressed(size);
    const bool ok = Compress(compressor, raw.data(), raw.size(),
                            compressed.data(), compressed.size(), &size);
    CloseCompressor(compressor);
    require(ok, "Cannot compress payload.");
    std::ofstream output(fs::path(argv[2]), std::ios::binary);
    output.write(reinterpret_cast<const char*>(compressed.data()), size);
    output.close();
    require(bool(output), "Cannot write payload.");
    std::cout << files.size() << " files; " << raw.size() << " -> " << size << " bytes\n";
    return 0;
  } catch (const std::exception& error) {
    std::cerr << error.what() << '\n';
    return 1;
  }
}
#else
struct Handle {
  HANDLE value = nullptr;
  ~Handle() { if (value) CloseHandle(value); }
};
std::wstring hash(const void* data, DWORD size) {
  unsigned char digest[32];
  require(BCryptHash(BCRYPT_SHA256_ALG_HANDLE, nullptr, 0,
                    static_cast<PUCHAR>(const_cast<void*>(data)), size,
                    digest, sizeof(digest)) == 0, "Cannot hash payload.");
  std::wstring result;
  for (auto byte : digest) {
    result += L"0123456789abcdef"[byte >> 4];
    result += L"0123456789abcdef"[byte & 15];
  }
  return result;
}
void extract(const void* data, DWORD size, const fs::path& target) {
  DECOMPRESSOR_HANDLE decompressor = nullptr;
  require(CreateDecompressor(COMPRESS_ALGORITHM_MSZIP, nullptr, &decompressor),
          "Cannot create decompressor.");
  SIZE_T rawSize = 0;
  Decompress(decompressor, data, size, nullptr, 0, &rawSize);
  if (!rawSize || rawSize > 2ULL * 1024 * 1024 * 1024) {
    CloseDecompressor(decompressor);
    throw std::runtime_error("Invalid payload size.");
  }
  Bytes raw(rawSize);
  const bool ok = Decompress(decompressor, data, size, raw.data(), raw.size(), &rawSize);
  CloseDecompressor(decompressor);
  require(ok, "Cannot decompress payload.");
  size_t position = 0;
  const auto count = read<uint32_t>(raw, position);
  for (uint32_t i = 0; i < count; ++i) {
    const auto nameSize = read<uint32_t>(raw, position);
    const auto fileSize = read<uint64_t>(raw, position);
    require(nameSize > 0 && nameSize <= raw.size() - position, "Invalid payload path.");
    const std::string name(reinterpret_cast<char*>(raw.data() + position), nameSize);
    position += nameSize;
    const auto relative = fs::u8path(name);
    require(!relative.is_absolute() && !relative.has_root_path() &&
            name.find(':') == std::string::npos && name.find('\0') == std::string::npos,
            "Unsafe payload path.");
    for (const auto& part : relative) require(part != L"..", "Unsafe payload path.");
    require(fileSize <= raw.size() - position, "Incomplete payload file.");
    const auto path = target / relative;
    fs::create_directories(path.parent_path());
    std::ofstream output(path, std::ios::binary);
    output.write(reinterpret_cast<const char*>(raw.data() + position), fileSize);
    output.close();
    require(bool(output), "Cannot write extracted file.");
    position += static_cast<size_t>(fileSize);
  }
  require(position == raw.size(), "Unexpected payload data.");
}
int WINAPI wWinMain(HINSTANCE instance, HINSTANCE, PWSTR arguments, int) {
  try {
    const auto resource = FindResourceW(instance, MAKEINTRESOURCEW(101), RT_RCDATA);
    require(resource != nullptr, "Missing application payload.");
    const DWORD size = SizeofResource(instance, resource);
    const void* data = LockResource(LoadResource(instance, resource));
    require(data && size, "Cannot load application payload.");
    const auto identity = hash(data, size);
    PWSTR local = nullptr;
    require(SUCCEEDED(SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr, &local)),
            "Cannot locate application cache.");
    fs::path cache = fs::path(local) / L"HiveCast" / L"portable";
    CoTaskMemFree(local);
    // Leave room for long Flutter asset names under the Windows path limit.
    const auto target = cache / identity.substr(0, 32);
    Handle mutex{CreateMutexW(nullptr, FALSE, (L"Local\\HiveCastPortable-" + identity).c_str())};
    require(mutex.value != nullptr, "Cannot lock application cache.");
    const auto wait = WaitForSingleObject(mutex.value, 120000);
    require(wait == WAIT_OBJECT_0 || wait == WAIT_ABANDONED, "Timed out preparing application cache.");
    if (!fs::exists(target / L".complete") || !fs::exists(target / L"hivecast.exe")) {
      fs::create_directories(cache);
      // A staging directory is never published until every file has been written.
      const auto staging = cache / (L".tmp-" + std::to_wstring(GetCurrentProcessId()) +
                                    L"-" + std::to_wstring(GetTickCount64()));
      require(fs::create_directory(staging), "Cannot create extraction directory.");
      try {
        extract(data, size, staging);
        require(fs::exists(staging / L"hivecast.exe"), "Payload has no application executable.");
        std::ofstream marker(staging / L".complete");
        marker << "HiveCast portable v1\n";
        marker.close();
        require(bool(marker), "Cannot finish application cache.");
        if (fs::exists(target)) fs::remove_all(target);
        fs::rename(staging, target);
      } catch (...) {
        std::error_code ignored;
        fs::remove_all(staging, ignored);
        throw;
      }
    }
    ReleaseMutex(mutex.value);
    // Diagnostic mode exercises extraction without opening a screen-sharing window.
    if (std::wstring(arguments) == L"--hivecast-extract-only") return 0;
    const auto executable = target / L"hivecast.exe";
    std::wstring command = L"\"" + executable.wstring() + L"\" " + arguments;
    STARTUPINFOW startup{sizeof(startup)};
    PROCESS_INFORMATION process{};
    require(CreateProcessW(executable.c_str(), command.data(), nullptr, nullptr, FALSE,
                           0, nullptr, target.c_str(), &startup, &process),
            "Cannot start HiveCast.");
    CloseHandle(process.hThread);
    CloseHandle(process.hProcess);
    return 0;
  } catch (const std::exception& error) {
    const std::string message = std::string("HiveCast could not start.\n\n") + error.what();
    MessageBoxA(nullptr, message.c_str(), "HiveCast", MB_OK | MB_ICONERROR);
    return 1;
  }
}
#endif
