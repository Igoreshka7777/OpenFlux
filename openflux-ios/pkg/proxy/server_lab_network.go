package proxy

import("context";"net";"net/http";"time")

type labDial func(context.Context,string,string)(net.Conn,error)

// The fallback is the user's existing Yandex edge, not another provider.
// The URL/Host/TLS ServerName remain open-flux.ru; certificate verification
// stays enabled. Only DNS/TCP failures trigger it, never HTTP auth failures.
func dialLabEndpoint(ctx context.Context,network,address string,dial labDial)(net.Conn,error){
 primary,cancel:=context.WithTimeout(ctx,4*time.Second)
 conn,err:=dial(primary,network,address);cancel()
 if err==nil || ctx.Err()!=nil || address!="open-flux.ru:443"{return conn,err}
 fallback,stop:=context.WithTimeout(ctx,4*time.Second);defer stop()
 return dial(fallback,network,"158.160.129.197:443")
}
var labTransport = func()*http.Transport{
 transport:=http.DefaultTransport.(*http.Transport).Clone()
 transport.Proxy=nil
 dialer:=&net.Dialer{Timeout:4*time.Second,KeepAlive:30*time.Second}
 transport.DialContext=func(ctx context.Context,network,address string)(net.Conn,error){return dialLabEndpoint(ctx,network,address,dialer.DialContext)}
 transport.TLSHandshakeTimeout=8*time.Second
 return transport
}()
func labHTTPClient(timeout time.Duration)*http.Client{
 return &http.Client{Timeout:timeout,Transport:labTransport,CheckRedirect:func(*http.Request,[]*http.Request)error{return http.ErrUseLastResponse}}
}
