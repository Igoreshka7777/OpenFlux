package proxy
import("context";"errors";"net";"testing")
func TestLabDNSFallbackOnlyToOwnedEdge(t *testing.T){
 calls:=[]string{}
 _,err:=dialLabEndpoint(context.Background(),"tcp","open-flux.ru:443",func(_ context.Context,_,address string)(net.Conn,error){calls=append(calls,address);if len(calls)==1{return nil,errors.New("DNS unavailable")};return nil,nil})
 if err!=nil||len(calls)!=2||calls[1]!="158.160.129.197:443"{t.Fatal("wrong fallback",calls,err)}
}
func TestLabDNSFallbackDoesNotChangeOtherHosts(t *testing.T){
 calls:=0
 _,_=dialLabEndpoint(context.Background(),"tcp","other.invalid:443",func(context.Context,string,string)(net.Conn,error){calls++;return nil,errors.New("offline")})
 if calls!=1{t.Fatal("unapproved fallback")}
}
func TestLabDNSFallbackHonorsCancellation(t *testing.T){
 ctx,cancel:=context.WithCancel(context.Background());cancel();calls:=0
 _,_=dialLabEndpoint(ctx,"tcp","open-flux.ru:443",func(context.Context,string,string)(net.Conn,error){calls++;return nil,context.Canceled})
 if calls!=1{t.Fatal("retried cancelled request")}
}
