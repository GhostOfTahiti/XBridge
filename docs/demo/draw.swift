// Draws the demo's pictures from scenes.glsl:  swift draw.swift <folder for the pictures>
import AppKit
import OpenGL.GL3
let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent(), out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."), size = 720
let parts = try String(contentsOf: here.appending(path: "scenes.glsl"), encoding: .utf8).components(separatedBy: "\n//// ")
var wanted = [kCGLPFAOpenGLProfile, CGLPixelFormatAttribute(UInt32(kCGLOGLPVersion_GL4_Core.rawValue)), CGLPixelFormatAttribute(0)], pixel: CGLPixelFormatObj?, count = GLint(0), context: CGLContextObj?
guard CGLChoosePixelFormat(&wanted, &pixel, &count) == kCGLNoError, let pixel, CGLCreateContext(pixel, nil, &context) == kCGLNoError else { print("This Mac can't draw here."); exit(1) }
CGLSetCurrentContext(context)
var picture = GLuint(0), frame = GLuint(0), corners = GLuint(0); glGenTextures(1, &picture); glBindTexture(GLenum(GL_TEXTURE_2D), picture); glTexImage2D(GLenum(GL_TEXTURE_2D), 0, GL_RGBA8, GLsizei(size), GLsizei(size), 0, GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE), nil)
glGenFramebuffers(1, &frame); glBindFramebuffer(GLenum(GL_FRAMEBUFFER), frame); glFramebufferTexture2D(GLenum(GL_FRAMEBUFFER), GLenum(GL_COLOR_ATTACHMENT0), GLenum(GL_TEXTURE_2D), picture, 0); glGenVertexArrays(1, &corners); glBindVertexArray(corners); glViewport(0, 0, GLsizei(size), GLsizei(size))
for part in parts.dropFirst() {
    let name = String(part.prefix { $0 != "\n" }), scene = part.dropFirst(name.count), program = glCreateProgram()
    // Each dot is the middle of nine, so edges come out smooth.
    for (kind, text) in [(GL_VERTEX_SHADER, "#version 410 core\nvoid main(){gl_Position=vec4(vec2(gl_VertexID%2,gl_VertexID/2)*4.-1.,0,1);}"), (GL_FRAGMENT_SHADER, "#version 410 core\nout vec4 o;\n\(parts[0])\n\(scene)\nvoid main(){vec3 c=vec3(0);for(int i=0;i<9;i++)c+=clamp(s((gl_FragCoord.xy+(vec2(i%3,i/3)-1.)/3.)/\(size / 2).-1.),0.,1.);o=vec4(c/9.,1);}")] {
        let shader = glCreateShader(GLenum(kind)); text.withCString { var c: UnsafePointer<GLchar>? = $0; glShaderSource(shader, 1, &c, nil) }; glCompileShader(shader)
        var ok = GLint(0); glGetShaderiv(shader, GLenum(GL_COMPILE_STATUS), &ok); if ok == 0 { var log = [GLchar](repeating: 0, count: 2000); glGetShaderInfoLog(shader, 2000, nil, &log); print(name, String(cString: log)); exit(1) }; glAttachShader(program, shader)
    }
    glLinkProgram(program); glUseProgram(program); glDrawArrays(GLenum(GL_TRIANGLES), 0, 3); var dots = [UInt8](repeating: 0, count: size * size * 4); glReadPixels(0, 0, GLsizei(size), GLsizei(size), GLenum(GL_RGBA), GLenum(GL_UNSIGNED_BYTE), &dots)
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: size * 4, bitsPerPixel: 32)!
    for y in 0..<size { dots.withUnsafeBufferPointer { bitmap.bitmapData!.advanced(by: (size - 1 - y) * size * 4).update(from: $0.baseAddress! + y * size * 4, count: size * 4) } }
    let d = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.82])!; try d.write(to: out.appending(path: name + ".jpg")); print(name, d.count / 1024, "KB")
}
