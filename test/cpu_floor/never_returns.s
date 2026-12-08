# Code check_cpu_floor.rb must pass. The path without the processor check ends in a call
# to a function typed NoReturn, and the guarded code sits right after that call, as LLVM
# laid out `amber encrypt` in amber_cli 2.0.22 (Beryl's AES-CBC). The function holds no
# return, so the code after the call is reached only from the guarded path.
        .text
        .globl  main
main:
        pushq   %rbx
        movl    $1, %eax
        xorl    %ecx, %ecx
        cpuid
        notl    %ecx
        testl   $0x80200, %ecx
        sete    has_ssse3_sse41(%rip)
        testl   %edi, %edi
        je      1f
        cmpb    $1, has_ssse3_sse41(%rip)
        jne     3f
        jmp     2f
1:
        call    "*raise<Fixture::Error>:NoReturn"
2:
        pshufb  %xmm1, %xmm0
3:
        popq    %rbx
        xorl    %eax, %eax
        ret

"*raise<Fixture::Error>:NoReturn":
        pushq   %rax
4:
        pause
        jmp     4b

        .bss
has_ssse3_sse41:
        .byte   0
