import SwiftUI
struct Sparkline:View{
 let samples:[Int]
 var body:some View{
 Canvas{ctx,size in
 let top=Double(max(1,samples.max() ?? 1))
 var line=Path()
 for (i,n) in samples.enumerated(){
 let p=CGPoint(x:size.width*CGFloat(i)/CGFloat(samples.count-1),y:size.height-2-(size.height-4)*Double(n)/top)
 if i==0{line.move(to:p)}else{line.addLine(to:p)}
 }
 var fill=line;fill.addLine(to:CGPoint(x:size.width,y:size.height));fill.addLine(to:CGPoint(x:0,y:size.height));fill.closeSubpath()
 ctx.fill(fill,with:.linearGradient(Gradient(colors:[.cyan.opacity(0.34),.blue.opacity(0.01)]),startPoint:.zero,endPoint:CGPoint(x:0,y:size.height)))
 ctx.stroke(line,with:.color(.blue),lineWidth:1.75)
 }.accessibilityLabel("Transfer speed over the last 50 seconds")
 }
}
