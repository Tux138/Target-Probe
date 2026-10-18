// Original finite JSON implementation for Target Probe; no third-party dependency.
#pragma once
#include <map>
#include <vector>
#include <string>
#include <variant>
#include <sstream>
#include <iomanip>
#include <stdexcept>
#include <cmath>
#include <cstring>
#include <cstdint>
#include <cctype>
struct J {
    using Obj=std::map<std::string,J>; using Arr=std::vector<J>;
    std::variant<std::nullptr_t,bool,int64_t,double,std::string,Obj,Arr> v=nullptr;
    J()=default; J(std::nullptr_t):v(nullptr){} J(bool x):v(x){} J(int x):v(int64_t(x)){}
    J(unsigned x):v(int64_t(x)){} J(long x):v(int64_t(x)){} J(unsigned long x):v(int64_t(x)){} J(int64_t x):v(x){} J(uint64_t x):v(int64_t(x)){}
    J(double x):v(std::isfinite(x)?decltype(v)(x):decltype(v)(nullptr)){}
    J(const char*x):v(std::string(x)){} J(std::string x):v(std::move(x)){} J(Obj x):v(std::move(x)){} J(Arr x):v(std::move(x)){}
    static J object(){return Obj{};} static J array(){return Arr{};}
    J& operator[](const std::string& k){if(!std::holds_alternative<Obj>(v))v=Obj{};return std::get<Obj>(v)[k];}
    const J& operator[](const std::string& k)const{static J nil;auto p=std::get_if<Obj>(&v);if(!p)return nil;auto i=p->find(k);return i==p->end()?nil:i->second;}
    Arr& arr(){return std::get<Arr>(v);} const Arr& arr()const{static Arr empty;auto p=std::get_if<Arr>(&v);return p?*p:empty;}
    void push(J x){if(!std::holds_alternative<Arr>(v))v=Arr{};arr().push_back(std::move(x));}
    std::string str(std::string d="")const{auto p=std::get_if<std::string>(&v);return p?*p:d;}
    int64_t num(int64_t d=0)const{auto p=std::get_if<int64_t>(&v);return p?*p:d;}
    bool null()const{return std::holds_alternative<std::nullptr_t>(v);}
    static std::string quote(const std::string&s){std::ostringstream o;o<<'"';for(unsigned char c:s){switch(c){case '"':o<<"\\\"";break;case '\\':o<<"\\\\";break;case '\n':o<<"\\n";break;case '\r':o<<"\\r";break;case '\t':o<<"\\t";break;default:if(c<32)o<<"\\u"<<std::hex<<std::setw(4)<<std::setfill('0')<<int(c)<<std::dec;else o<<c;}}o<<'"';return o.str();}
    std::string dump(int indent=-1,int depth=0)const{
        if(null())return "null";if(auto p=std::get_if<bool>(&v))return *p?"true":"false";
        if(auto p=std::get_if<int64_t>(&v))return std::to_string(*p);
        if(auto p=std::get_if<double>(&v)){std::ostringstream o;o<<std::setprecision(15)<<*p;return o.str();}
        if(auto p=std::get_if<std::string>(&v))return quote(*p);
        bool ob=std::holds_alternative<Obj>(v);std::string o=ob?"{":"[";size_t n=0;
        auto add=[&](const std::string&k,const J&x){if(n++)o+=",";if(indent>=0)o+="\n"+std::string((depth+1)*indent,' ');if(ob)o+=quote(k)+(indent>=0?": ":":");o+=x.dump(indent,depth+1);};
        if(ob){for(auto&[k,x]:std::get<Obj>(v))add(k,x);}else for(auto&x:arr())add("",x);
        if(n&&indent>=0)o+="\n"+std::string(depth*indent,' ');return o+(ob?"}":"]");
    }
    struct Parser;
    static J parse(const std::string&s);
};
struct J::Parser{
    const std::string&s;size_t i=0;void ws(){while(i<s.size()&&isspace((unsigned char)s[i]))++i;}
    char take(){if(i>=s.size())throw std::runtime_error("JSON truncated");return s[i++];}
    void need(char c){ws();if(take()!=c)throw std::runtime_error("JSON syntax");}
    std::string string(){need('"');std::string o;while(true){char c=take();if(c=='"')break;if((unsigned char)c<32)throw std::runtime_error("JSON control");if(c!='\\'){o+=c;continue;}c=take();switch(c){case '"':case '\\':case '/':o+=c;break;case 'b':o+='\b';break;case 'f':o+='\f';break;case 'n':o+='\n';break;case 'r':o+='\r';break;case 't':o+='\t';break;case 'u':{unsigned u=0;for(int k=0;k<4;++k){char h=take();int v=h>='0'&&h<='9'?h-'0':h>='a'&&h<='f'?h-'a'+10:h>='A'&&h<='F'?h-'A'+10:-1;if(v<0)throw std::runtime_error("JSON hex");u=u*16+v;}if(u<128)o+=char(u);else if(u<2048){o+=char(192|(u>>6));o+=char(128|(u&63));}else{o+=char(224|(u>>12));o+=char(128|((u>>6)&63));o+=char(128|(u&63));}break;}default:throw std::runtime_error("JSON escape");}}return o;}
    J value(int depth=0){if(depth>64)throw std::runtime_error("JSON depth");ws();if(i>=s.size())throw std::runtime_error("JSON empty");char c=s[i];if(c=='"')return string();if(c=='{'||c=='['){++i;bool ob=c=='{';J o=ob?J::object():J::array();ws();if(i<s.size()&&s[i]==(ob?'}':']')){++i;return o;}while(true){if(ob){auto k=string();need(':');o[k]=value(depth+1);}else o.push(value(depth+1));ws();char e=take();if(e==(ob?'}':']'))return o;if(e!=',')throw std::runtime_error("JSON separator");}}
        for(auto p:{"true","false","null"}){size_t n=strlen(p);if(s.compare(i,n,p)==0){i+=n;return p[0]=='t'?J(true):p[0]=='f'?J(false):J();}}
        size_t a=i;while(i<s.size()&&(isdigit((unsigned char)s[i])||s[i]=='-'||s[i]=='+'||s[i]=='.'||s[i]=='e'||s[i]=='E'))++i;if(i==a)throw std::runtime_error("JSON value");auto n=s.substr(a,i-a);return n.find_first_of(".eE")==std::string::npos?J((int64_t)std::stoll(n)):J(std::stod(n));
    }
};
inline J J::parse(const std::string&s){Parser p{s};J x=p.value();p.ws();if(p.i!=s.size())throw std::runtime_error("JSON trailing");return x;}
