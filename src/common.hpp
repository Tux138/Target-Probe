#pragma once
#include <windows.h>
#include <filesystem>
#include <fstream>
#include <functional>
#include <chrono>
#include <cstring>
#include "json.hpp"
namespace fs=std::filesystem;
std::string utf8(const std::wstring& s);std::wstring wide(const std::string&s);
std::string now(); fs::path exePath(); fs::path systemDir();
void writeFile(const fs::path&p,const std::string&s);J readJson(const fs::path&p);
J modules();J fileVersion(const fs::path&p);J systemInfo(const fs::path&output);
struct Evidence{
    fs::path path,logpath;J root=J::object();
    Evidence(fs::path p,fs::path log,std::string kind);
    void save();void log(const std::string&s);
    void check(std::string id,std::string status,std::string reason,J value=nullptr,std::string unit="",std::string api="",int64_t code=0,std::string domain="",std::string name="",uint64_t ms=0);
};
void probeDisplay(Evidence& e);void probeEnum(Evidence&e,bool noDriver);void probeGpu(Evidence&e,int index);
void probePair(Evidence&e,int accessor,int peer,bool execute);void probeNvml(Evidence&e);void probeFft(Evidence&e,int index,const fs::path&library);
fs::path findCufft();
constexpr uint64_t BufferBudget=16ull*1024*1024;
