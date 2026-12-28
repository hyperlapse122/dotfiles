import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.jar.JarFile;
import java.util.stream.StreamSupport;
import jdk.internal.org.objectweb.asm.ClassReader;
import jdk.internal.org.objectweb.asm.ClassWriter;
import jdk.internal.org.objectweb.asm.Opcodes;
import jdk.internal.org.objectweb.asm.tree.AbstractInsnNode;
import jdk.internal.org.objectweb.asm.tree.ClassNode;
import jdk.internal.org.objectweb.asm.tree.FrameNode;
import jdk.internal.org.objectweb.asm.tree.InsnList;
import jdk.internal.org.objectweb.asm.tree.InsnNode;
import jdk.internal.org.objectweb.asm.tree.JumpInsnNode;
import jdk.internal.org.objectweb.asm.tree.LabelNode;
import jdk.internal.org.objectweb.asm.tree.LdcInsnNode;
import jdk.internal.org.objectweb.asm.tree.MethodInsnNode;
import jdk.internal.org.objectweb.asm.tree.MethodNode;
import jdk.internal.org.objectweb.asm.tree.VarInsnNode;

/**
 * Makes `avdmanager list avd` survive an AVD whose system image is in another SDK.
 *
 * <p>AvdManagerCli.displayAvdList dereferences AvdInfo.getSystemImage(), which is null when the
 * active SDK does not hold the image, although such an AVD is valid and boots. The patched method
 * skips the Target and Based on lines for it and goes on with its Tag/ABI line.
 *
 * <p>Reads the class from the jar in args[0] and writes the patched one under args[1]. Fails when
 * the method no longer has the expected shape.
 */
class AvdmanagerForeignImages {
  static final String CLI = "com/android/sdklib/tool/AvdManagerCli";

  public static void main(String[] args) throws Exception {
    var cli = new ClassNode();
    try (var jar = new JarFile(args[0])) {
      var bytes = jar.getInputStream(jar.getEntry(CLI + ".class")).readAllBytes();
      new ClassReader(bytes).accept(cli, ClassReader.EXPAND_FRAMES);
    }

    var method =
        only(
            cli.methods.stream()
                .filter(m -> m.name.equals("displayAvdList") && !m.desc.equals("()V"))
                .toList());
    var stored =
        (VarInsnNode)
            only(
                    find(
                        method,
                        i -> i instanceof MethodInsnNode call && call.name.equals("getSystemImage")))
                .getNext()
                .getNext();
    AbstractInsnNode resume =
        only(find(method, i -> i instanceof LdcInsnNode l && " Tag/ABI: %s/%s\n".equals(l.cst)));
    while (!(resume instanceof FrameNode)) {
      resume = resume.getPrevious();
    }
    var resumeFrame = (FrameNode) resume;
    while (!(resume instanceof LabelNode)) {
      resume = resume.getPrevious();
    }

    // The frame at the Tag/ABI line also holds the image's details and release
    // name, so the null path must define both.
    int image = stored.var;
    var present = new LabelNode();
    var guard = new InsnList();
    guard.add(new VarInsnNode(Opcodes.ALOAD, image));
    guard.add(new JumpInsnNode(Opcodes.IFNONNULL, present));
    for (int local = image + 1; local < resumeFrame.local.size(); local++) {
      guard.add(new InsnNode(Opcodes.ACONST_NULL));
      guard.add(new VarInsnNode(Opcodes.ASTORE, local));
    }
    guard.add(new JumpInsnNode(Opcodes.GOTO, (LabelNode) resume));
    guard.add(present);
    var locals = resumeFrame.local.subList(0, image + 1).toArray();
    guard.add(new FrameNode(Opcodes.F_NEW, locals.length, locals, 0, null));
    method.instructions.insert(stored, guard);

    var writer = new ClassWriter(ClassWriter.COMPUTE_MAXS);
    cli.accept(writer);
    var target = Path.of(args[1], CLI + ".class");
    Files.createDirectories(target.getParent());
    Files.write(target, writer.toByteArray());
  }

  static List<AbstractInsnNode> find(
      MethodNode method, java.util.function.Predicate<AbstractInsnNode> matches) {
    return StreamSupport.stream(method.instructions.spliterator(), false).filter(matches).toList();
  }

  static <T> T only(List<T> found) {
    if (found.size() != 1) {
      throw new IllegalStateException("displayAvdList changed: " + found.size() + " matches");
    }
    return found.get(0);
  }
}
