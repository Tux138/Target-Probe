#include "status.hpp"
#include <filesystem>
#include <fstream>
#include <iostream>
static void require(bool ok,const char*message){if(!ok)throw std::runtime_error(message);}
int wmain(int argc,wchar_t**argv){try{
    require(argc==2,"field JSON path required");
    std::ifstream file(std::filesystem::path(argv[1]),std::ios::binary);
    require(bool(file),"cannot read field evidence");
    J original=J::parse(std::string(std::istreambuf_iterator<char>(file),{}));
    J display,worker;
    for(const auto&w:original["workers"].arr()){
        if(w["kind"].str()=="display")display=w;
        if(w["kind"].str()=="enum")worker=w;
    }
    require(original["simulation"].str()=="none","expected real field evidence");
    require(worker["status"].str()=="FAIL"&&!failedChecks(worker),"fixture must reproduce stale FAIL");
    J fixed=worker;
    require(normalizeNoNvidia(fixed,display),"field normalization not applied");
    require(fixed["status"].str()=="UNSUPPORTED"&&!failedChecks(fixed),"stale aggregate not cleared");
    require(fixed["data"]["cuda_device_count"].num(-1)==0,"no CUDA count");
    require(worker["status"].str()=="FAIL","original evidence mutated");
    J present=display;present["data"]["nvidia_hardware"]=true;
    J broken=worker;for(auto&c:broken["checks"].arr())if(c["id"].str()=="driver.load")c["status"]="FAIL";
    require(!normalizeNoNvidia(broken,present)&&failedChecks(broken),"NVIDIA hardware driver failure hidden");
    J unknown=display;unknown["data"]["nvidia_hardware"]=nullptr;
    require(!normalizeNoNvidia(broken,unknown),"unknown hardware converted to absence");
    J incompatible=broken;for(auto&c:incompatible["checks"].arr())if(c["id"].str()=="driver.load")c["error"]["code"]=193;
    require(!normalizeNoNvidia(incompatible,display)&&failedChecks(incompatible),"incompatible driver hidden");
    J timeout=worker;timeout["checks"].push(J::Obj{{"id","worker.timeout"},{"status","FAIL"}});
    require(normalizeNoNvidia(timeout,display)&&timeout["status"].str()=="FAIL","independent failure erased");
    std::cout<<"PASS: real-field stale status, original preservation, present/unknown hardware, incompatible driver, independent failure\n";
    return 0;
}catch(const std::exception&ex){std::cerr<<ex.what()<<"\n";return 1;}}
