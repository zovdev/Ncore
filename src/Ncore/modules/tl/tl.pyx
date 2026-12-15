# Copyright 2026 zovdev
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

# distutils: language = c
# cython: language_level = 3
# cython: boundscheck = False
# cython: wraparound = False
# cython: nonecheck = False
# cython: cdivision = True
# cython: initializedcheck = False
# cython: infer_types = True
# cython: unraisable_tracebacks = True
# cython: freethreading_compatible = True

import os

from gzip import decompress as _gzip_decompress


from libc.stdint cimport (uint8_t, uint16_t, int16_t, uint32_t, int32_t, uint64_t, int64_t)
from libc.string cimport memcpy, memset, memcmp
from libc.stdlib cimport malloc, realloc, free


cdef extern from "Python.h":
    void Py_INCREF(PyObject* o)
    void Py_DECREF(PyObject* o)
    void Py_XDECREF(PyObject* o)
    Py_ssize_t PyObject_IsTrue(object o) except -1
    int Py_IsNone(PyObject* o)
    int Py_IsTrue(PyObject* o)
    bint PyDict_Check(object o)
    bint PyUnicode_Check(object o)
    bint PyBytes_Check(object o)
    bint PyByteArray_Check(object o)
    bint PyList_Check(object o)
    bint PyTuple_Check(object o)
    bint PyLong_Check(object o)
    bint PyFloat_Check(object o)
    PyObject* Py_True
    PyObject* Py_False
    object PyBytes_FromStringAndSize(const char* s, Py_ssize_t n)
    char* PyBytes_AS_STRING(object o)
    Py_ssize_t PyBytes_GET_SIZE(object o)
    char* PyByteArray_AS_STRING(object o)
    Py_ssize_t PyByteArray_GET_SIZE(object o)
    const char* PyUnicode_AsUTF8AndSize(object o, Py_ssize_t* size) except NULL
    object PyUnicode_DecodeUTF8(const char* s, Py_ssize_t size, const char* errors)
    object PyUnicode_FromStringAndSize(const char* s, Py_ssize_t size)
    Py_ssize_t PyUnicode_GetLength(object o)
    object PyDict_New()
    object _PyDict_NewPresized(Py_ssize_t n)
    PyObject* PyDict_GetItemWithError(object d, object key)
    int PyDict_SetItem(object d, object key, object v) except -1
    object PyList_New(Py_ssize_t n)
    int PyList_SetItem(object l, Py_ssize_t i, object v) except -1
    Py_ssize_t PyList_GET_SIZE(object o)
    PyObject* PyList_GET_ITEM(object list, Py_ssize_t index)
    int64_t PyLong_AsLongLong(object o) except? -1
    uint64_t PyLong_AsUnsignedLongLong(object o) except? -1
    double PyFloat_AsDouble(object o) except? -1.0
    int PyObject_GetBuffer(object o, Py_buffer* view, int flags) except -1
    void PyBuffer_Release(Py_buffer* view)
    object PyObject_GetItem(object o, object key)
    int PyEval_SaveThread()
    void PyEval_RestoreThread(int tstate)
    void PyErr_Clear()
    int PyErr_Occurred()


cdef extern from "Python.h":
    ctypedef struct Py_buffer:
        void* buf
        PyObject* obj
        Py_ssize_t len
        int readonly
    ctypedef struct PyObject:
        Py_ssize_t ob_refcnt


cdef enum Py_buffer_flags:
    PyBUF_SIMPLE = 0


cdef extern from *:
    """
    #if defined(Py_GIL_DISABLED)
    #define NC_TL_FT 1
    #else
    #define NC_TL_FT 0
    #endif
    """
    int NC_TL_FT


cdef extern from *:
    int64_t __Pyx_PyLong_As_int64_t(PyObject* x) except? -1
    uint64_t __Pyx_PyLong_As_uint64_t(PyObject* x) except? -1
    double __Pyx_PyFloat_AsDouble(PyObject* x) except? -1.0


__all__ = [
    "pack", "unpack", "get_tl_object", "load_schema",
    "schema_info", "TLParser", "CoreMessage", "MsgContainer",
]


ctypedef enum TKind:
    K_NAT = 0
    K_I32
    K_I64
    K_DOUBLE
    K_I128
    K_I256
    K_STR
    K_BYTES
    K_TRUE
    K_BOOL
    K_VEC
    K_OBJ
    K_ANY


ctypedef struct TNode:
    uint8_t kind
    uint8_t bare
    int32_t ref
    int32_t elem


ctypedef struct TLFieldS:
    int32_t name_off
    int32_t tnode
    int32_t aux
    uint8_t fbits
    uint8_t bit
    PyObject* py_name


ctypedef struct TLCtorS:
    uint32_t id
    int32_t name_off
    int32_t result_off
    int32_t first_field
    int32_t nfields
    uint8_t is_func
    uint8_t _pad0
    uint16_t _pad1
    PyObject* py_name


ctypedef struct TLTypeS:
    int32_t name_off
    int32_t first_ctor
    int32_t nctors
    int32_t _pad


ctypedef struct Schema:
    char* pool
    size_t pool_len
    size_t pool_cap
    int32_t* pool_map
    uint32_t pool_mask
    uint32_t pool_count
    TNode* nodes
    int32_t nnodes
    TLCtorS* ctors
    int32_t nctors
    TLFieldS* fields
    int32_t nfields
    TLTypeS* types
    int32_t ntypes
    int32_t* id_table
    uint32_t id_mask
    int32_t* name_table
    int32_t* name_keys
    uint32_t name_mask
    int32_t* type_table
    uint32_t type_mask


DEF FB_COND = 1
DEF FB_NAT = 2

DEF MAX_NATS = 8

cdef uint32_t CONST_VECTOR_ID = 0x1CB5C415
cdef uint32_t CONST_BOOL_TRUE = 0x997275B5
cdef uint32_t CONST_BOOL_FALSE = 0xBC799737
cdef uint32_t CONST_GZIP_ID = 0x3072CFA1
cdef uint32_t CONST_MSGCONTAINER_ID = 0x73F1F8DC
cdef uint32_t CONST_COREMESSAGE_ID = 0x5BB8E511
cdef uint32_t CONST_RPCRESULT_ID = 0xF35C6D01

cdef object _UNDERSCORE = "_"


cdef inline uint32_t _hash_bytes(const char* s, size_t n) nogil:
    cdef uint32_t h = 2166136261u
    cdef size_t i
    for i in range(n):
        h = (h ^ <uint8_t>s[i]) * 16777619u
    return h


cdef inline uint32_t _hash_u32(uint32_t v) nogil:
    v = (v ^ (v >> 16)) * 0x45d9f3bu
    v = (v ^ (v >> 16)) * 0x45d9f3bu
    return v ^ (v >> 16)


cdef int _pool_map_insert(Schema* s, int32_t off) nogil:
    cdef uint32_t h
    cdef uint32_t idx
    cdef int32_t i
    cdef uint32_t newmask
    cdef int32_t* nm
    if (s.pool_count + 1) * 2 > s.pool_mask + 1:
        newmask = (s.pool_mask + 1) * 2 - 1
        nm = <int32_t*>malloc(sizeof(int32_t) * (newmask + 1))
        if nm == NULL:
            return -1
        for i in range(<int32_t>(newmask + 1)):
            nm[i] = -1
        for i in range(<int32_t>(s.pool_mask + 1)):
            if s.pool_map[i] != -1:
                h = _hash_bytes(s.pool + s.pool_map[i], strlen_c(s.pool + s.pool_map[i]))
                idx = h & newmask
                while nm[idx] != -1:
                    idx = (idx + 1) & newmask
                nm[idx] = s.pool_map[i]
        free(s.pool_map)
        s.pool_map = nm
        s.pool_mask = newmask
    h = _hash_bytes(s.pool + off, strlen_c(s.pool + off))
    idx = h & s.pool_mask
    while s.pool_map[idx] != -1:
        idx = (idx + 1) & s.pool_mask
    s.pool_map[idx] = off
    s.pool_count += 1
    return 0


cdef int _pool_append(Schema* s, const char* data, size_t n) nogil:
    cdef size_t want
    cdef char* np
    cdef int32_t off
    cdef uint32_t h
    cdef uint32_t idx
    cdef int32_t ex
    if s.pool_map != NULL:
        h = _hash_bytes(data, n)
        idx = h & s.pool_mask
        while s.pool_map[idx] != -1:
            ex = s.pool_map[idx]
            if strlen_c(s.pool + ex) == n and memcmp(s.pool + ex, data, n) == 0:
                return ex
            idx = (idx + 1) & s.pool_mask
    if s.pool_len + n + 1 > s.pool_cap:
        want = s.pool_cap * 2
        while want < s.pool_len + n + 1:
            want = want * 2
        np = <char*>realloc(s.pool, want)
        if np == NULL:
            return -1
        s.pool = np
        s.pool_cap = want
    memcpy(s.pool + s.pool_len, data, n)
    s.pool[s.pool_len + n] = 0
    off = <int32_t>s.pool_len
    s.pool_len += n + 1
    if s.pool_map != NULL:
        if _pool_map_insert(s, off) != 0:
            return -1
    return off


cdef struct ScanState:
    const char* data
    size_t size
    size_t pos
    Schema* sch
    int is_func


cdef inline int _ss_skip_ws(ScanState* st) nogil:
    cdef char c
    while st.pos < st.size:
        c = st.data[st.pos]
        if c == ' ' or c == '\t' or c == '\r' or c == '\n':
            st.pos += 1
        elif c == '/' and st.pos + 1 < st.size and st.data[st.pos + 1] == '/':
            while st.pos < st.size and st.data[st.pos] != '\n':
                st.pos += 1
        else:
            return 0
    return 0


cdef inline bint _ss_peek(ScanState* st, char c) nogil:
    _ss_skip_ws(st)
    if st.pos < st.size and st.data[st.pos] == c:
        return 1
    return 0


cdef inline int _ss_expect(ScanState* st, char c) nogil:
    _ss_skip_ws(st)
    if st.pos < st.size and st.data[st.pos] == c:
        st.pos += 1
        return 0
    return -1


cdef bint _is_ident_char(char c) nogil:
    if (c >= 'a' and c <= 'z') or (c >= 'A' and c <= 'Z') or (c >= '0' and c <= '9') or c == '_':
        return 1
    return 0


cdef int _ss_read_ident(ScanState* st, size_t* start, size_t* len, bint allow_dot) nogil:
    _ss_skip_ws(st)
    if st.pos >= st.size:
        return -1
    if not _is_ident_char(st.data[st.pos]):
        return -1
    start[0] = st.pos
    while st.pos < st.size:
        c = st.data[st.pos]
        if _is_ident_char(c):
            st.pos += 1
        elif allow_dot and c == '.' and st.pos + 1 < st.size and _is_ident_char(st.data[st.pos + 1]):
            st.pos += 1
        else:
            break
    len[0] = st.pos - start[0]
    return 0


cdef int _ss_read_digits(ScanState* st, int32_t* out) nogil:
    _ss_skip_ws(st)
    cdef int32_t v = 0
    cdef size_t n = 0
    cdef char c
    while st.pos < st.size:
        c = st.data[st.pos]
        if c >= '0' and c <= '9':
            v = v * 10 + (<uint8_t>c - 48)
            st.pos += 1
            n += 1
        else:
            break
    if n == 0:
        return -1
    out[0] = v
    return 0


cdef int _ss_skip_braced(ScanState* st) nogil:
    _ss_skip_ws(st)
    if st.pos >= st.size:
        return 0
    cdef char open_c = st.data[st.pos]
    cdef char close_c
    if open_c == '{':
        close_c = '}'
    elif open_c == '[':
        close_c = ']'
    else:
        return 0
    cdef int depth = 0
    cdef size_t p = st.pos
    while p < st.size:
        if st.data[p] == open_c:
            depth += 1
        elif st.data[p] == close_c:
            depth -= 1
            if depth == 0:
                st.pos = p + 1
                return 0
        p += 1
    return -1


cdef int _sch_push_node(Schema* s, uint8_t kind, uint8_t bare, int32_t ref, int32_t elem) nogil:
    cdef TNode n
    cdef TNode* nn
    cdef int idx = s.nnodes
    n.kind = kind
    n.bare = bare
    n.ref = ref
    n.elem = elem
    if s.nnodes % 256 == 0:
        nn = <TNode*>realloc(s.nodes, sizeof(TNode) * (s.nnodes + 256))
        if nn == NULL:
            return -1
        s.nodes = nn
    s.nodes[s.nnodes] = n
    s.nnodes += 1
    return idx


cdef int _sch_push_type(Schema* s, int32_t name_off) nogil:
    cdef int i
    cdef TLTypeS t
    cdef TLTypeS* nt
    for i in range(s.ntypes):
        if s.types[i].name_off == name_off:
            return i
    t.name_off = name_off
    t.first_ctor = -1
    t.nctors = 0
    t._pad = 0
    if s.ntypes % 256 == 0:
        nt = <TLTypeS*>realloc(s.types, sizeof(TLTypeS) * (s.ntypes + 256))
        if nt == NULL:
            return -1
        s.types = nt
    s.types[s.ntypes] = t
    s.ntypes += 1
    return s.ntypes - 1


cdef int _builtin_kind(const char* name, size_t n, bint* is_builtin, uint8_t* kind, uint8_t* bare) nogil:
    is_builtin[0] = 0
    if n == 3 and memcmp(name, "int", 3) == 0:
        kind[0] = K_I32; is_builtin[0] = 1; bare[0] = 1
    elif n == 4 and memcmp(name, "long", 4) == 0:
        kind[0] = K_I64; is_builtin[0] = 1; bare[0] = 1
    elif n == 6 and memcmp(name, "double", 6) == 0:
        kind[0] = K_DOUBLE; is_builtin[0] = 1; bare[0] = 1
    elif n == 6 and memcmp(name, "string", 6) == 0:
        kind[0] = K_STR; is_builtin[0] = 1; bare[0] = 1
    elif n == 5 and memcmp(name, "bytes", 5) == 0:
        kind[0] = K_BYTES; is_builtin[0] = 1; bare[0] = 1
    elif n == 6 and memcmp(name, "int128", 6) == 0:
        kind[0] = K_I128; is_builtin[0] = 1; bare[0] = 1
    elif n == 6 and memcmp(name, "int256", 6) == 0:
        kind[0] = K_I256; is_builtin[0] = 1; bare[0] = 1
    elif n == 1 and name[0] == '#':
        kind[0] = K_I32; is_builtin[0] = 1; bare[0] = 1
    elif n == 4 and memcmp(name, "Bool", 4) == 0:
        kind[0] = K_BOOL; is_builtin[0] = 1; bare[0] = 0
    elif n == 4 and memcmp(name, "True", 4) == 0:
        kind[0] = K_TRUE; is_builtin[0] = 1; bare[0] = 1
    elif n == 4 and memcmp(name, "true", 4) == 0:
        kind[0] = K_TRUE; is_builtin[0] = 1; bare[0] = 1
    elif n == 6 and memcmp(name, "Object", 6) == 0:
        kind[0] = K_ANY; is_builtin[0] = 1; bare[0] = 0
    return 0


cdef int _ss_parse_type(ScanState* st, int32_t* node_out, int32_t* cond_nat_name, int32_t* cond_bit) nogil:
    cdef Schema* s = st.sch
    cdef char c
    cdef size_t start, ln
    cdef bint is_bang = 0, is_percent = 0
    cdef const char* name
    cdef int32_t elem = 0
    cdef size_t dot
    cdef size_t base_len
    cdef int32_t off
    cdef int32_t bit = 0
    cdef size_t k
    cdef int32_t inner = 0
    cdef int32_t tmp_nat = -1, tmp_bit = -1
    cdef bint is_builtin = 0
    cdef uint8_t kind = 0, bare = 0
    cdef int32_t noff
    cdef uint8_t ref_bare = 0

    cond_nat_name[0] = -1
    cond_bit[0] = -1
    _ss_skip_ws(st)
    if st.pos >= st.size:
        return -1

    c = st.data[st.pos]
    if c == '!':
        is_bang = 1
        st.pos += 1
    elif c == '%':
        is_percent = 1
        st.pos += 1
    elif c == '#':
        st.pos += 1
        node_out[0] = _sch_push_node(s, K_I32, 1, 0, 0)
        if node_out[0] < 0:
            return -1
        return 0

    if _ss_read_ident(st, &start, &ln, 1) != 0:
        return -1
    name = st.data + start

    if is_bang:
        node_out[0] = _sch_push_node(s, K_ANY, 0, 0, 0)
        return 0 if node_out[0] >= 0 else -1

    if (ln == 6 and (memcmp(name, "Vector", 6) == 0 or memcmp(name, "vector", 6) == 0)) and _ss_peek(st, '<'):
        if _ss_expect(st, '<') != 0:
            return -1
        if _ss_parse_type(st, &elem, cond_nat_name, cond_bit) != 0:
            return -1
        if _ss_expect(st, '>') != 0:
            return -1
        if cond_nat_name[0] >= 0:
            return -1
        node_out[0] = _sch_push_node(s, K_VEC, 0 if name[0] == 'V' else 1, 0, elem)
        return 0 if node_out[0] >= 0 else -1

    dot = ln
    while dot > 0 and name[dot - 1] >= '0' and name[dot - 1] <= '9':
        dot -= 1
    if dot > 0 and name[dot - 1] == '.' and dot >= 2:
        base_len = dot - 1
        off = _pool_append(s, st.data + start, base_len)
        if off < 0:
            return -1
        bit = 0
        for k in range(dot, ln):
            bit = bit * 10 + (<uint8_t>name[k] - 48)
        if bit > 63:
            return -1
        if _ss_expect(st, '?') != 0:
            return -1
        if _ss_parse_type(st, &inner, &tmp_nat, &tmp_bit) != 0:
            return -1
        if tmp_nat >= 0:
            return -1
        cond_nat_name[0] = off
        cond_bit[0] = bit
        node_out[0] = inner
        return 0

    _builtin_kind(name, ln, &is_builtin, &kind, &bare)
    if is_builtin:
        node_out[0] = _sch_push_node(s, kind, bare, 0, 0)
        return 0 if node_out[0] >= 0 else -1

    noff = _pool_append(s, name, ln)
    if noff < 0:
        return -1
    ref_bare = 1 if (name[0] >= 'a' and name[0] <= 'z') else 0
    if is_percent:
        ref_bare = 1
    node_out[0] = _sch_push_node(s, K_OBJ, ref_bare, -(noff + 1), 0)
    return 0 if node_out[0] >= 0 else -1


cdef int _ss_parse_decl(ScanState* st) nogil:
    cdef Schema* s = st.sch
    cdef size_t p, line_end, save, p2, start, ln, fstart, fln
    cdef char c2, c
    cdef uint32_t v
    cdef int32_t tmp, foff, res_off
    cdef const char* cname
    cdef int32_t name_off
    cdef uint32_t cid = 0
    cdef int32_t first_field
    cdef int32_t nfields = 0
    cdef int32_t cond_nat = -1, cond_bit = -1
    cdef int32_t tnode
    cdef TLFieldS* nf
    cdef TLCtorS* nc

    _ss_skip_ws(st)
    if st.pos >= st.size:
        return 1

    if st.data[st.pos] == '-':
        p = st.pos
        line_end = p
        while line_end < st.size and st.data[line_end] != '\n' and st.data[line_end] != '\r':
            line_end += 1
        if line_end - p == 15 and memcmp(st.data + p, "---functions---", 15) == 0:
            st.is_func = 1
            st.pos = line_end
            return 0
        if line_end - p == 11 and memcmp(st.data + p, "---types---", 11) == 0:
            st.is_func = 0
            st.pos = line_end
            return 0
        return -1

    if _ss_read_ident(st, &start, &ln, 1) != 0:
        return -1
    cname = st.data + start
    name_off = _pool_append(s, cname, ln)
    if name_off < 0:
        return -1

    _ss_skip_ws(st)
    if st.pos < st.size and st.data[st.pos] == '#':
        save = st.pos
        st.pos += 1
        p2 = st.pos
        while p2 < st.size:
            c2 = st.data[p2]
            if (c2 >= '0' and c2 <= '9') or (c2 >= 'a' and c2 <= 'f') or (c2 >= 'A' and c2 <= 'F'):
                p2 += 1
            else:
                break
        if p2 > st.pos:
            v = 0
            while st.pos < p2:
                c2 = st.data[st.pos]
                if c2 >= '0' and c2 <= '9':
                    v = (v << 4) | <uint32_t>(<uint8_t>c2 - 48)
                elif c2 >= 'a' and c2 <= 'f':
                    v = (v << 4) | <uint32_t>(<uint8_t>c2 - 87)
                else:
                    v = (v << 4) | <uint32_t>(<uint8_t>c2 - 55)
                st.pos += 1
            cid = v
        else:
            st.pos = save

    if _ss_skip_braced(st) != 0:
        return -1
    if _ss_peek(st, '?'):
        st.pos += 1
    if _ss_peek(st, '#'):
        st.pos += 1
        if _ss_skip_braced(st) != 0:
            return -1
    _ss_skip_ws(st)
    if st.pos < st.size and st.data[st.pos] >= '0' and st.data[st.pos] <= '9':
        tmp = 0
        if _ss_read_digits(st, &tmp) != 0:
            return -1
        if _ss_expect(st, '*') == 0:
            if _ss_skip_braced(st) != 0:
                return -1
        else:
            return -1

    first_field = s.nfields

    while not _ss_peek(st, '='):
        _ss_skip_ws(st)
        if st.pos >= st.size:
            return -1
        if st.data[st.pos] == '=':
            break
        if _ss_read_ident(st, &fstart, &fln, 0) != 0:
            return -1
        if _ss_expect(st, ':') != 0:
            return -1
        cond_nat = -1
        cond_bit = -1
        if _ss_parse_type(st, &tnode, &cond_nat, &cond_bit) != 0:
            return -1
        if tnode < 0:
            return -1
        foff = _pool_append(s, st.data + fstart, fln)
        if foff < 0:
            return -1
        if s.nfields % 256 == 0:
            nf = <TLFieldS*>realloc(s.fields, sizeof(TLFieldS) * (s.nfields + 256))
            if nf == NULL:
                return -1
            s.fields = nf
        s.fields[s.nfields].name_off = foff
        s.fields[s.nfields].tnode = tnode
        s.fields[s.nfields].aux = cond_nat
        s.fields[s.nfields].fbits = FB_COND if cond_nat >= 0 else 0
        s.fields[s.nfields].bit = <uint8_t>(cond_bit if cond_bit >= 0 else 0)
        s.fields[s.nfields].py_name = NULL
        s.nfields += 1
        nfields += 1

    if _ss_expect(st, '=') != 0:
        return -1
    if _ss_read_ident(st, &start, &ln, 1) != 0:
        return -1
    res_off = _pool_append(s, st.data + start, ln)
    if res_off < 0:
        return -1
    cdef int depth
    while 1:
        _ss_skip_ws(st)
        if st.pos >= st.size:
            return -1
        c = st.data[st.pos]
        if _is_ident_char(c):
            if _ss_read_ident(st, &start, &ln, 1) != 0:
                return -1
        elif c == '<':
            depth = 0
            while st.pos < st.size:
                c = st.data[st.pos]
                st.pos += 1
                if c == '<':
                    depth += 1
                elif c == '>':
                    depth -= 1
                    if depth == 0:
                        break
            if depth != 0:
                return -1
        elif c == ';':
            break
        else:
            return -1
    if _ss_expect(st, ';') != 0:
        return -1

    if s.nctors % 256 == 0:
        nc = <TLCtorS*>realloc(s.ctors, sizeof(TLCtorS) * (s.nctors + 256))
        if nc == NULL:
            return -1
        s.ctors = nc
    s.ctors[s.nctors].id = cid
    s.ctors[s.nctors].name_off = name_off
    s.ctors[s.nctors].result_off = res_off
    s.ctors[s.nctors].first_field = first_field
    s.ctors[s.nctors].nfields = nfields
    s.ctors[s.nctors].is_func = <uint8_t>st.is_func
    s.ctors[s.nctors].py_name = NULL
    s.nctors += 1

    _sch_push_type(s, res_off)
    return 0


cdef int _tl_scan_text(Schema* s, const char* data, size_t size) nogil:
    cdef ScanState st
    st.data = data
    st.size = size
    st.pos = 0
    st.sch = s
    st.is_func = 0
    cdef int r
    cdef int decls = 0
    while True:
        r = _ss_parse_decl(&st)
        if r == 1:
            break
        if r != 0:
            return -(<int>(st.pos + 1))
        decls += 1
    return decls


cdef int _sch_finish(Schema* s) except -1:
    cdef int32_t i, j, t, ci
    cdef int32_t noff
    cdef int32_t nat_off, nat_field, nat_slot
    cdef TLCtorS* ct
    cdef TLFieldS* f
    cdef TLFieldS* f2
    cdef TNode* n
    cdef dict interned = {}
    cdef bytes nb
    cdef object nm

    _sch_build_type_table(s)

    for i in range(s.nnodes):
        n = &s.nodes[i]
        if n.kind == K_OBJ and n.ref < 0:
            noff = -n.ref - 1
            t = _sch_find_type(s, s.pool + noff)
            if t < 0:
                ci = _sch_find_ctor_linear(s, s.pool + noff)
                if ci >= 0:
                    t = _sch_find_type(s, s.pool + s.ctors[ci].result_off)
            if t < 0:
                raise ValueError("tl: unknown type '%s' referenced in scheme" % _pool_bytes(s, noff).decode('utf-8', 'replace'))
            n.ref = t

    for ci in range(s.nctors):
        ct = &s.ctors[ci]
        t = _sch_find_type(s, s.pool + ct.result_off)
        if t >= 0:
            if s.types[t].first_ctor < 0:
                s.types[t].first_ctor = ci
            s.types[t].nctors += 1

    for ci in range(s.nctors):
        ct = &s.ctors[ci]
        for i in range(ct.nfields):
            f = &s.fields[ct.first_field + i]
            if f.fbits & FB_COND:
                nat_off = <int32_t>f.aux
                nat_field = -1
                for j in range(ct.nfields):
                    f2 = &s.fields[ct.first_field + j]
                    if (f2.fbits & FB_COND) == 0 and s.nodes[f2.tnode].kind == K_I32 \
                            and _pool_eq(s, f2.name_off, nat_off):
                        nat_field = j
                        break
                if nat_field < 0:
                    raise ValueError("tl: conditional field references missing flags variable '%s'" % _pool_bytes(s, nat_off).decode('utf-8', 'replace'))
                f.aux = nat_field
        nat_slot = 0
        for j in range(ct.nfields):
            f = &s.fields[ct.first_field + j]
            if (f.fbits & FB_COND) == 0 and s.nodes[f.tnode].kind == K_I32 and _is_nat_name(s, f.name_off):
                f.fbits |= FB_NAT
                f.aux = nat_slot
                nat_slot += 1
        if nat_slot > MAX_NATS:
            raise ValueError("tl: too many flags variables in '%s'" % _pool_bytes(s, ct.name_off).decode('utf-8', 'replace'))
        for i in range(ct.nfields):
            f = &s.fields[ct.first_field + i]
            if f.fbits & FB_COND:
                f.aux = s.fields[ct.first_field + <int32_t>f.aux].aux
                if f.aux < 0:
                    raise ValueError("tl: broken flags wiring in '%s'" % _pool_bytes(s, ct.name_off).decode('utf-8', 'replace'))

    for ci in range(s.nctors):
        ct = &s.ctors[ci]
        nb = _pool_bytes(s, ct.name_off)
        nm = interned.get(nb)
        if nm is None:
            nm = nb.decode('utf-8')
            interned[nb] = nm
        ct.py_name = <PyObject*>nm
        Py_INCREF(ct.py_name)
    for i in range(s.nfields):
        f = &s.fields[i]
        nb = _pool_bytes(s, f.name_off)
        nm = interned.get(nb)
        if nm is None:
            nm = nb.decode('utf-8')
            interned[nb] = nm
        f.py_name = <PyObject*>nm
        Py_INCREF(f.py_name)

    _sch_build_ctor_tables(s)
    return 0


cdef inline bint _is_nat_name(Schema* s, int32_t name_off) nogil:
    cdef const char* p = s.pool + name_off
    if p[0] != 'f':
        return 0
    if p[1] != 'l' or p[2] != 'a' or p[3] != 'g' or p[4] != 's':
        return 0
    cdef int i = 5
    while p[i] >= '0' and p[i] <= '9':
        i += 1
    return p[i] == 0


cdef inline size_t strlen_c(const char* p) nogil:
    cdef size_t n = 0
    while p[n] != 0:
        n += 1
    return n


cdef bytes _pool_bytes(Schema* s, int32_t off):
    cdef size_t n = strlen_c(s.pool + off)
    return PyBytes_FromStringAndSize(s.pool + off, n)


cdef inline bint _pool_eq(Schema* s, int32_t a, int32_t b) nogil:
    cdef const char* pa = s.pool + a
    cdef const char* pb = s.pool + b
    cdef size_t i = 0
    while pa[i] != 0 and pb[i] != 0 and pa[i] == pb[i]:
        i += 1
    return pa[i] == pb[i]


cdef int _sch_find_type(Schema* s, const char* name) nogil:
    cdef size_t n = strlen_c(name)
    cdef uint32_t mask = s.type_mask
    if mask == 0:
        return -1
    cdef uint32_t h = _hash_bytes(name, n)
    cdef uint32_t idx = h & mask
    cdef int32_t tv
    cdef int32_t noff
    cdef int32_t cn
    while True:
        tv = s.type_table[idx]
        if tv == -1:
            return -1
        noff = s.types[tv].name_off
        if strlen_c(s.pool + noff) == n and memcmp(s.pool + noff, name, n) == 0:
            return tv
        idx = (idx + 1) & mask
    return -1

cdef int _sch_build_ctor_tables(Schema* s) except -1:
    cdef uint32_t cap, mask, i
    cdef int32_t ci
    cdef uint32_t h, idx
    cdef TLCtorS* ct

    cap = 8
    while cap < <uint32_t>(s.nctors * 2):
        cap = cap << 1
    mask = cap - 1
    s.id_table = <int32_t*>malloc(sizeof(int32_t) * cap)
    if s.id_table == NULL:
        raise MemoryError()
    for i in range(cap):
        s.id_table[i] = -1
    s.id_mask = mask
    for ci in range(s.nctors):
        ct = &s.ctors[ci]
        if ct.id == 0:
            continue
        h = _hash_u32(ct.id)
        idx = h & mask
        while s.id_table[idx] != -1:
            if s.ctors[s.id_table[idx]].id == ct.id:
                break
            idx = (idx + 1) & mask
        if s.id_table[idx] == -1:
            s.id_table[idx] = ci

    cap = 8
    while cap < <uint32_t>((s.nctors + 64) * 2):
        cap = cap << 1
    mask = cap - 1
    s.name_table = <int32_t*>malloc(sizeof(int32_t) * cap)
    s.name_keys = <int32_t*>malloc(sizeof(int32_t) * cap)
    if s.name_table == NULL or s.name_keys == NULL:
        raise MemoryError()
    for i in range(cap):
        s.name_table[i] = -1
        s.name_keys[i] = -1
    s.name_mask = mask
    for ci in range(s.nctors):
        _sch_name_insert(s, s.ctors[ci].name_off, ci)
    return 0


cdef int _sch_build_type_table(Schema* s) except -1:
    cdef uint32_t cap, mask, i
    cdef int32_t ti
    cdef uint32_t h, idx
    cap = 8
    while cap < <uint32_t>(s.ntypes * 2 + 2):
        cap = cap << 1
    mask = cap - 1
    s.type_table = <int32_t*>malloc(sizeof(int32_t) * cap)
    if s.type_table == NULL:
        raise MemoryError()
    for i in range(cap):
        s.type_table[i] = -1
    s.type_mask = mask
    for ti in range(s.ntypes):
        h = _hash_bytes(s.pool + s.types[ti].name_off, strlen_c(s.pool + s.types[ti].name_off))
        idx = h & mask
        while s.type_table[idx] != -1:
            idx = (idx + 1) & mask
        s.type_table[idx] = ti
    return 0


cdef int _sch_name_insert(Schema* s, int32_t name_off, int32_t ci) nogil:
    cdef uint32_t mask = s.name_mask
    cdef const char* name
    cdef size_t n
    cdef uint32_t h
    cdef uint32_t idx
    cdef int32_t exn
    if mask == 0 or s.name_keys == NULL:
        return -1
    name = s.pool + name_off
    n = strlen_c(name)
    h = _hash_bytes(name, n)
    idx = h & mask
    while s.name_table[idx] != -1:
        exn = s.name_keys[idx]
        if strlen_c(s.pool + exn) == n and memcmp(s.pool + exn, name, n) == 0:
            return 0
        idx = (idx + 1) & mask
    s.name_table[idx] = ci
    s.name_keys[idx] = name_off
    return 0


cdef int _sch_find_ctor_by_name(Schema* s, const char* name, size_t n) nogil:
    cdef uint32_t mask = s.name_mask
    if mask == 0 or s.name_keys == NULL:
        return -1
    cdef uint32_t h = _hash_bytes(name, n)
    cdef uint32_t idx = h & mask
    cdef int32_t cv
    cdef int32_t kn
    while True:
        cv = s.name_table[idx]
        if cv == -1:
            return -1
        kn = s.name_keys[idx]
        if strlen_c(s.pool + kn) == n and memcmp(s.pool + kn, name, n) == 0:
            return cv
        idx = (idx + 1) & mask
    return -1


cdef int _sch_find_ctor_linear(Schema* s, const char* name) nogil:
    cdef int32_t ci
    cdef int32_t cn
    for ci in range(s.nctors):
        cn = s.ctors[ci].name_off
        if _pool_eq(s, cn, <int32_t>(name - s.pool)):
            return ci
    return -1


cdef int _sch_find_ctor_by_id(Schema* s, uint32_t id) nogil:
    cdef uint32_t mask = s.id_mask
    if mask == 0 or id == 0:
        return -1
    cdef uint32_t idx = _hash_u32(id) & mask
    cdef int32_t cv
    while True:
        cv = s.id_table[idx]
        if cv == -1:
            return -1
        if s.ctors[cv].id == id:
            return cv
        idx = (idx + 1) & mask


cdef int _sch_inject_gzip(Schema* s) except -1:
    cdef int32_t off, foff, node
    cdef TLFieldS* nf

    off = _pool_append_c(s, b"gzip_packed")
    foff = _pool_append_c(s, b"packed_data")
    node = _sch_push_node(s, K_BYTES, 1, 0, 0)
    if node < 0:
        raise MemoryError()
    if s.nfields % 256 == 0:
        nf = <TLFieldS*>realloc(s.fields, sizeof(TLFieldS) * (s.nfields + 256))
        if nf == NULL:
            raise MemoryError()
        s.fields = nf
    _sch_add_ctor(s, CONST_GZIP_ID, off, s.nfields, 1, 0)
    s.fields[s.nfields].name_off = foff
    s.fields[s.nfields].tnode = node
    s.fields[s.nfields].aux = -1
    s.fields[s.nfields].fbits = 0
    s.fields[s.nfields].bit = 0
    s.fields[s.nfields].py_name = NULL
    s.nfields += 1
    _sch_push_type(s, _pool_append_c(s, b"Object"))

    return 0


cdef int _sch_add_ctor(Schema* s, uint32_t cid, int32_t name_off, int32_t first_field, int32_t nfields, uint8_t is_func) nogil:
    cdef TLCtorS* nc
    if s.nctors % 256 == 0:
        nc = <TLCtorS*>realloc(s.ctors, sizeof(TLCtorS) * (s.nctors + 256))
        if nc == NULL:
            return -1
        s.ctors = nc
    s.ctors[s.nctors].id = cid
    s.ctors[s.nctors].name_off = name_off
    s.ctors[s.nctors].result_off = name_off
    s.ctors[s.nctors].first_field = first_field
    s.ctors[s.nctors].nfields = nfields
    s.ctors[s.nctors].is_func = is_func
    s.ctors[s.nctors].py_name = NULL
    s.nctors += 1
    return 0


cdef int _pool_append_c(Schema* s, bytes data):
    cdef const char* p
    cdef size_t n
    p = PyBytes_AS_STRING(data)
    n = PyBytes_GET_SIZE(data)
    return _pool_append(s, p, n)


cdef class TLRegistry:
    cdef Schema* s
    cdef readonly list sources

    def __cinit__(self):
        self.s = NULL

    cdef void _free_schema(self):
        cdef int i
        if self.s != NULL:
            if self.s.pool != NULL:
                free(self.s.pool)
            if self.s.nodes != NULL:
                free(self.s.nodes)
            if self.s.ctors != NULL:
                for i in range(self.s.nctors):
                    if self.s.ctors[i].py_name != NULL:
                        Py_DECREF(self.s.ctors[i].py_name)
                free(self.s.ctors)
            if self.s.fields != NULL:
                for i in range(self.s.nfields):
                    if self.s.fields[i].py_name != NULL:
                        Py_DECREF(self.s.fields[i].py_name)
                free(self.s.fields)
            if self.s.types != NULL:
                free(self.s.types)
            if self.s.id_table != NULL:
                free(self.s.id_table)
            if self.s.name_table != NULL:
                free(self.s.name_table)
            if self.s.name_keys != NULL:
                free(self.s.name_keys)
            if self.s.type_table != NULL:
                free(self.s.type_table)
            if self.s.pool_map != NULL:
                free(self.s.pool_map)
            free(self.s)
            self.s = NULL


cdef TLRegistry _REG = None


cdef TLRegistry _get_registry():
    if _REG is None:
        raise RuntimeError("tl: схема не загружена")
    return _REG


cdef TLRegistry _build_registry(api_data, mtproto_data, sources):
    cdef TLRegistry reg = TLRegistry()
    reg.sources = list(sources)
    cdef Schema* s = <Schema*>malloc(sizeof(Schema))
    if s == NULL:
        raise MemoryError()
    memset(s, 0, sizeof(Schema))
    reg.s = s
    s.pool = <char*>malloc(1024)
    s.pool_cap = 1024
    s.pool_len = 0
    s.pool[0] = 0
    s.pool_map = <int32_t*>malloc(sizeof(int32_t) * 65536)
    if s.pool_map == NULL:
        raise MemoryError()
    for i in range(65536):
        s.pool_map[i] = -1
    s.pool_mask = 65535
    s.pool_count = 0

    if _sch_push_node(s, K_ANY, 0, 0, 0) < 0:
        raise MemoryError()

    cdef const char* p
    cdef size_t n
    cdef int r
    try:
        if mtproto_data is not None:
            p = PyBytes_AS_STRING(mtproto_data)
            n = PyBytes_GET_SIZE(mtproto_data)
            with nogil:
                r = _tl_scan_text(s, p, n)
            if r < 0:
                raise ValueError("tl: ошибка разбора mtproto.tl на позиции %d" % (-r - 1))
        if api_data is not None:
            p = PyBytes_AS_STRING(api_data)
            n = PyBytes_GET_SIZE(api_data)
            with nogil:
                r = _tl_scan_text(s, p, n)
            if r < 0:
                raise ValueError("tl: ошибка разбора api.tl на позиции %d" % (-r - 1))

        _sch_inject_gzip(s)
        _sch_finish(s)
    except:
        reg._free_schema()
        raise
    return reg

cdef str _scheme_dir():
    return os.path.join(os.path.dirname(os.path.abspath(__file__)), "scheme")

def load_schema(api_path=None, mtproto_path=None, api_text=None, mtproto_text=None):
    global _REG
    cdef bytes api_data = None, mtp_data = None
    cdef list sources = []
    cdef str scheme_dir = _scheme_dir()

    if api_text is not None:
        api_data = api_text.encode("utf-8") if isinstance(api_text, str) else api_text
        sources.append("<api.tl memory>")
    else:
        if api_path is None:
            api_path = os.path.join(scheme_dir, "api.tl")
        if not os.path.isfile(api_path):
            raise FileNotFoundError("Ncore.tl: не найден %s (схема должна лежать в Ncore/scheme/)" % api_path)
        with open(api_path, "rb") as f:
            api_data = f.read()
        sources.append(api_path)

        if mtproto_path is None:
            mtproto_path = os.path.join(scheme_dir, "mtproto.tl")
        if not os.path.isfile(mtproto_path):
            raise FileNotFoundError("Ncore.tl: не найден %s (схема должна лежать в Ncore/scheme/)" % mtproto_path)
        with open(mtproto_path, "rb") as f:
            mtp_data = f.read()
        sources.append(mtproto_path)

    if mtproto_text is not None:
        mtp_data = mtproto_text.encode("utf-8") if isinstance(mtproto_text, str) else mtproto_text
        if "<mtproto.tl memory>" not in sources:
            sources.append("<mtproto.tl memory>")

    _REG = _build_registry(api_data, mtp_data, sources)
    return schema_info()


def schema_info():
    cdef TLRegistry reg = _get_registry()
    cdef Schema* s = reg.s
    cdef int i
    cdef int nfunc = 0
    for i in range(s.nctors):
        if s.ctors[i].is_func:
            nfunc += 1
    return {
        "constructors": s.nctors,
        "types": s.ntypes,
        "fields": s.nfields,
        "type_nodes": s.nnodes,
        "functions": nfunc,
        "pool_bytes": s.pool_len,
        "sources": list(reg.sources),
    }


cdef extern from "Python.h":
    object PyLong_FromLong(long v)
    object PyLong_FromLongLong(long long v)
    object PyFloat_FromDouble(double v)
    int PyDict_Contains(object d, object key) except -1


cdef enum:
    OP_CONST32 = 1
    OP_I64 = 2
    OP_F64 = 3
    OP_BLOB = 4
    OP_RAW = 5
    OP_VECSIL = 6


ctypedef union WVal:
    uint32_t u32
    int64_t i64
    double d
    const char* ptr


ctypedef struct WOp:
    uint8_t op
    uint8_t pad
    uint16_t _r
    uint32_t len
    WVal v


ctypedef struct PackCtx:
    WOp ops_inline[72]
    WOp* ops
    size_t nops
    size_t cops
    bint ops_heap
    PyObject* refs_inline[16]
    PyObject** refs
    size_t nrefs
    size_t crefs
    bint refs_heap
    PyObject* fvals_inline[64]
    PyObject** fvals
    size_t nfvals
    size_t cfvals
    bint fvals_heap
    bint has_vecsil
    size_t total
    Schema* sch


cdef void _pc_init(PackCtx* c, Schema* sch) noexcept nogil:
    c.sch = sch
    c.ops = c.ops_inline
    c.nops = 0
    c.cops = 72
    c.ops_heap = 0
    c.refs = c.refs_inline
    c.nrefs = 0
    c.crefs = 16
    c.refs_heap = 0
    c.fvals = c.fvals_inline
    c.nfvals = 0
    c.cfvals = 64
    c.fvals_heap = 0
    c.has_vecsil = 0
    c.total = 0


cdef int _pc_free(PackCtx* c) except -1:
    cdef size_t i
    for i in range(c.nrefs):
        Py_XDECREF(c.refs[i])
    if c.refs_heap:
        free(c.refs)
    c.refs = NULL
    c.nrefs = 0
    c.crefs = 0
    c.refs_heap = 0
    for i in range(c.nfvals):
        if c.fvals[i] != NULL:
            Py_XDECREF(c.fvals[i])
            c.fvals[i] = NULL
    if c.fvals_heap:
        free(c.fvals)
    c.fvals = NULL
    c.nfvals = 0
    c.cfvals = 0
    c.fvals_heap = 0
    if c.ops_heap:
        free(c.ops)
    c.ops = NULL
    c.ops_heap = 0
    c.nops = 0
    c.cops = 0
    c.has_vecsil = 0
    c.total = 0
    return 0


cdef int _pc_grow_ops(PackCtx* c) noexcept nogil:
    cdef size_t want
    cdef WOp* no
    if c.nops == c.cops:
        want = c.cops * 2
        if want == 0:
            want = 32
        if c.ops_heap:
            no = <WOp*>realloc(c.ops, sizeof(WOp) * want)
        else:
            no = <WOp*>malloc(sizeof(WOp) * want)
            if no != NULL and c.nops > 0:
                memcpy(no, c.ops, sizeof(WOp) * c.nops)
        if no == NULL:
            return -1
        c.ops = no
        c.cops = want
        c.ops_heap = 1
    return 0


cdef int _pc_grow_refs(PackCtx* c) noexcept nogil:
    cdef size_t want
    cdef PyObject** nr
    if c.nrefs == c.crefs:
        want = c.crefs * 2
        nr = <PyObject**>malloc(sizeof(PyObject*) * want)
        if nr == NULL:
            return -1
        if c.nrefs > 0:
            memcpy(nr, c.refs, sizeof(PyObject*) * c.nrefs)
        if c.refs_heap:
            free(c.refs)
        c.refs = nr
        c.crefs = want
        c.refs_heap = 1
    return 0


cdef int _pc_const32(PackCtx* c, uint32_t v) except -1:
    if _pc_grow_ops(c) != 0:
        raise MemoryError()
    c.ops[c.nops].op = OP_CONST32
    c.ops[c.nops].pad = 0
    c.ops[c.nops].len = 4
    c.ops[c.nops].v.u32 = v
    c.nops += 1
    c.total += 4
    return 0


cdef int _pc_i64(PackCtx* c, int64_t v) except -1:
    if _pc_grow_ops(c) != 0:
        raise MemoryError()
    c.ops[c.nops].op = OP_I64
    c.ops[c.nops].pad = 0
    c.ops[c.nops].len = 8
    c.ops[c.nops].v.i64 = v
    c.nops += 1
    c.total += 8
    return 0


cdef int _pc_f64(PackCtx* c, double v) except -1:
    if _pc_grow_ops(c) != 0:
        raise MemoryError()
    c.ops[c.nops].op = OP_F64
    c.ops[c.nops].pad = 0
    c.ops[c.nops].len = 8
    c.ops[c.nops].v.d = v
    c.nops += 1
    c.total += 8
    return 0


cdef int _pc_blob(PackCtx* c, const char* ptr, uint32_t ln) except -1:
    cdef uint8_t hdr
    cdef uint8_t pad
    if ln >= 0x1000000:
        raise ValueError("tl: строка/байты слишком длинные (>= 16MB)")
    if _pc_grow_ops(c) != 0:
        raise MemoryError()
    hdr = 4 if ln >= 254 else 1
    pad = <uint8_t>((-(<int>(hdr) + <int>(ln))) & 3)
    c.ops[c.nops].op = OP_BLOB
    c.ops[c.nops].pad = pad
    c.ops[c.nops].len = ln
    c.ops[c.nops].v.ptr = ptr
    c.nops += 1
    c.total += hdr + ln + pad
    return 0


cdef int _pc_raw(PackCtx* c, const char* ptr, uint32_t ln) except -1:
    if _pc_grow_ops(c) != 0:
        raise MemoryError()
    c.ops[c.nops].op = OP_RAW
    c.ops[c.nops].pad = 0
    c.ops[c.nops].len = ln
    c.ops[c.nops].v.ptr = ptr
    c.nops += 1
    c.total += ln
    return 0


cdef int _pc_vecsil(PackCtx* c, uint8_t kind, list lst, uint32_t count) except -1:
    if _pc_grow_ops(c) != 0:
        raise MemoryError()
    if _pc_keep(c, lst) != 0:
        raise MemoryError()
    c.ops[c.nops].op = OP_VECSIL
    c.ops[c.nops].pad = kind
    c.ops[c.nops].len = count
    c.ops[c.nops].v.ptr = <const char*><PyObject*>lst
    c.nops += 1
    c.has_vecsil = 1
    c.total += <size_t>count * (8 if kind == K_I64 or kind == K_DOUBLE else 4)
    return 0


cdef int _pc_keep(PackCtx* c, object o) except -1:
    if _pc_grow_refs(c) != 0:
        raise MemoryError()
    Py_INCREF(<PyObject*>o)
    c.refs[c.nrefs] = <PyObject*>o
    c.nrefs += 1
    return 0


cdef int64_t _conv_i32(object v) except? -1:
    cdef int64_t x
    cdef uint64_t u
    if not PyLong_Check(v):
        raise TypeError("tl: ожидается int, получено %s" % type(v).__name__)
    try:
        x = <int64_t>v
    except OverflowError:
        u = <uint64_t>v
        if u > 0xFFFFFFFF:
            raise OverflowError("tl: значение не помещается в int32: %s" % v)
        return <int64_t>u
    if x < -0x80000000LL or x > 0xFFFFFFFFLL:
        raise OverflowError("tl: значение не помещается в int32: %s" % v)
    return x


cdef int64_t _conv_i64(object v) except? -1:
    cdef int64_t x
    cdef uint64_t u
    if not PyLong_Check(v):
        raise TypeError("tl: ожидается int, получено %s" % type(v).__name__)
    try:
        x = <int64_t>v
        return x
    except OverflowError:
        u = <uint64_t>v
        return <int64_t>u


cdef int _plan_value(PackCtx* c, int32_t node, object v) except -1:
    cdef Schema* s = c.sch
    cdef TNode* n = &s.nodes[node]
    cdef uint8_t k = n.kind
    cdef uint8_t ek
    cdef const char* ptr
    cdef Py_ssize_t slen = 0
    cdef uint32_t count
    cdef int64_t iv
    cdef double dv
    cdef object b
    cdef list lst
    cdef tuple tpl
    cdef Py_ssize_t j

    if k == K_I64:
        iv = _conv_i64(v)
        return _pc_i64(c, iv)

    if k == K_STR:
        if PyUnicode_Check(v):
            ptr = PyUnicode_AsUTF8AndSize(v, &slen)
            _pc_keep(c, v)
            return _pc_blob(c, ptr, <uint32_t>slen)
        if PyBytes_Check(v):
            _pc_keep(c, v)
            return _pc_blob(c, PyBytes_AS_STRING(v), <uint32_t>PyBytes_GET_SIZE(v))
        if PyByteArray_Check(v):
            _pc_keep(c, v)
            return _pc_blob(c, PyByteArray_AS_STRING(v), <uint32_t>PyByteArray_GET_SIZE(v))
        raise TypeError("tl: string ожидает str/bytes, получено %s" % type(v).__name__)

    if k == K_I32:
        iv = _conv_i32(v)
        return _pc_const32(c, <uint32_t>iv)

    if k == K_DOUBLE:
        dv = <double>v
        return _pc_f64(c, dv)

    if k == K_I128 or k == K_I256:
        if PyLong_Check(v):
            try:
                b = v.to_bytes(16 if k == K_I128 else 32, "little", signed=True)
            except OverflowError:
                b = v.to_bytes(16 if k == K_I128 else 32, "little", signed=False)
            _pc_keep(c, b)
            return _pc_raw(c, PyBytes_AS_STRING(b), 16 if k == K_I128 else 32)
        if PyBytes_Check(v) and PyBytes_GET_SIZE(v) == (16 if k == K_I128 else 32):
            _pc_keep(c, v)
            return _pc_raw(c, PyBytes_AS_STRING(v), 16 if k == K_I128 else 32)
        if PyByteArray_Check(v) and PyByteArray_GET_SIZE(v) == (16 if k == K_I128 else 32):
            _pc_keep(c, v)
            return _pc_raw(c, PyByteArray_AS_STRING(v), 16 if k == K_I128 else 32)
        raise TypeError("tl: int128/int256 ожидает int или bytes(%d), получено %s" % (16 if k == K_I128 else 32, type(v).__name__))

    if k == K_BYTES:
        if PyBytes_Check(v):
            _pc_keep(c, v)
            return _pc_blob(c, PyBytes_AS_STRING(v), <uint32_t>PyBytes_GET_SIZE(v))
        if PyByteArray_Check(v):
            _pc_keep(c, v)
            return _pc_blob(c, PyByteArray_AS_STRING(v), <uint32_t>PyByteArray_GET_SIZE(v))
        raise TypeError("tl: bytes ожидает bytes/bytearray, получено %s" % type(v).__name__)

    if k == K_TRUE:
        return 0

    if k == K_BOOL:
        if PyObject_IsTrue(v):
            return _pc_const32(c, CONST_BOOL_TRUE)
        return _pc_const32(c, CONST_BOOL_FALSE)

    if k == K_VEC:
        if PyList_Check(v):
            lst = <list>v
            count = <uint32_t>len(lst)
            if not n.bare:
                _pc_const32(c, CONST_VECTOR_ID)
            _pc_const32(c, count)
            ek = s.nodes[n.elem].kind
            if (ek == K_I64 or ek == K_DOUBLE or ek == K_I32 or ek == K_BOOL) and count > 4:
                return _pc_vecsil(c, ek, lst, count)
            for j in range(<Py_ssize_t>count):
                _plan_value(c, n.elem, lst[j])
            return 0
        if PyTuple_Check(v):
            tpl = <tuple>v
            count = <uint32_t>len(tpl)
            if not n.bare:
                _pc_const32(c, CONST_VECTOR_ID)
            _pc_const32(c, count)
            for j in range(<Py_ssize_t>count):
                _plan_value(c, n.elem, tpl[j])
            return 0
        lst = list(v)
        count = <uint32_t>len(lst)
        if not n.bare:
            _pc_const32(c, CONST_VECTOR_ID)
        _pc_const32(c, count)
        for j in range(<Py_ssize_t>count):
            _plan_value(c, n.elem, lst[j])
        return 0

    if k == K_OBJ:
        return _plan_object(c, v, n.bare, n.ref)

    if k == K_ANY:
        if PyDict_Check(v):
            return _plan_object(c, v, 0, -1)
        if PyBytes_Check(v):
            _pc_keep(c, v)
            return _pc_raw(c, PyBytes_AS_STRING(v), <uint32_t>PyBytes_GET_SIZE(v))
        if PyByteArray_Check(v):
            _pc_keep(c, v)
            return _pc_raw(c, PyByteArray_AS_STRING(v), <uint32_t>PyByteArray_GET_SIZE(v))
        raise TypeError("tl: Object ожидает dict или bytes, получено %s" % type(v).__name__)

    raise ValueError("tl: неизвестный тип поля (kind=%d)" % k)


cdef int _plan_object(PackCtx* c, object v, uint8_t bare, int32_t type_idx) except -1:
    cdef Schema* s = c.sch
    cdef dict dd
    cdef PyObject* upv
    cdef object nm
    cdef const char* np
    cdef Py_ssize_t nlen = 0
    cdef int32_t ci
    cdef TLCtorS* ct

    if not PyDict_Check(v):
        raise TypeError("tl: ожидается dict, получено %s" % type(v).__name__)
    dd = <dict>v
    upv = PyDict_GetItemWithError(dd, _UNDERSCORE)
    if upv == NULL:
        if PyErr_Occurred() != 0:
            return -1
        if bare and type_idx >= 0 and s.types[type_idx].nctors == 1:
            ci = s.types[type_idx].first_ctor
        else:
            raise ValueError("Object must have '_' field")
    else:
        nm = <object>upv
        if not PyUnicode_Check(nm):
            raise TypeError("tl: '_' должен быть str, получено %s" % type(nm).__name__)
        np = PyUnicode_AsUTF8AndSize(nm, &nlen)
        ci = _sch_find_ctor_by_name(s, np, <size_t>nlen)
        if ci < 0:
            raise ValueError("Unknown constructor: %s" % nm)

    ct = &s.ctors[ci]
    if not bare:
        if ct.id == 0:
            raise ValueError("tl: конструктор '%s' не имеет id и не может быть сериализован boxed" % _pool_bytes(s, ct.name_off).decode('utf-8', 'replace'))
        _pc_const32(c, ct.id)
    return _plan_ctor_fields(c, ct, dd)


cdef int _pc_fvals_grow(PackCtx* c, size_t need) noexcept nogil:
    cdef size_t want
    cdef PyObject** nf
    if c.nfvals + need > c.cfvals:
        want = c.cfvals * 2
        while want < c.nfvals + need:
            want = want * 2
        nf = <PyObject**>malloc(sizeof(PyObject*) * want)
        if nf == NULL:
            return -1
        if c.nfvals > 0:
            memcpy(nf, c.fvals, sizeof(PyObject*) * c.nfvals)
        if c.fvals_heap:
            free(c.fvals)
        c.fvals = nf
        c.cfvals = want
        c.fvals_heap = 1
    return 0


cdef int _plan_ctor_fields(PackCtx* c, TLCtorS* ct, dict d) except -1:
    cdef Schema* s = c.sch
    cdef int32_t i
    cdef uint32_t natvals[MAX_NATS]
    cdef TLFieldS* f
    cdef TNode* nd
    cdef PyObject* pv
    cdef size_t base = c.nfvals
    cdef int32_t nfields = ct.nfields
    cdef int32_t _first = ct.first_field

    memset(natvals, 0, sizeof(natvals))
    if _pc_fvals_grow(c, <size_t>nfields) != 0:
        raise MemoryError()
    c.nfvals = base + <size_t>nfields
    try:
        for i in range(nfields):
            c.fvals[base + i] = NULL
            f = &s.fields[_first + i]
            if f.fbits & FB_NAT:
                continue
            pv = PyDict_GetItemWithError(d, <object>f.py_name)
            if pv == NULL:
                if PyErr_Occurred() != 0:
                    return -1
                continue
            if f.fbits & FB_COND:
                if Py_IsNone(pv):
                    continue
                nd = &s.nodes[f.tnode]
                if nd.kind == K_TRUE:
                    if Py_IsTrue(pv):
                        natvals[f.aux] |= (<uint32_t>1 << f.bit)
                    continue
                c.fvals[base + i] = pv
                Py_INCREF(pv)
                natvals[f.aux] |= (<uint32_t>1 << f.bit)
            else:
                c.fvals[base + i] = pv
                Py_INCREF(pv)

        for i in range(nfields):
            f = &s.fields[_first + i]
            if f.fbits & FB_NAT:
                _pc_const32(c, natvals[f.aux])
                continue
            pv = c.fvals[base + i]
            if pv == NULL or Py_IsNone(pv):
                if f.fbits & FB_COND:
                    continue
                raise KeyError("tl: у конструктора '%s' отсутствует обязательное поле '%s'" %
                               (_pool_bytes(s, ct.name_off).decode('utf-8', 'replace'),
                                _pool_bytes(s, f.name_off).decode('utf-8', 'replace')))
            _plan_value(c, f.tnode, <object>pv)
    finally:
        for i in range(nfields):
            if c.fvals[base + i] != NULL:
                Py_DECREF(c.fvals[base + i])
                c.fvals[base + i] = NULL
        c.nfvals = base
    return 0


cdef inline uint32_t _wop_size(WOp* op) noexcept nogil:
    if op.op == OP_BLOB:
        return (<uint32_t>(4 if op.len >= 254 else 1)) + op.len + op.pad
    if op.op == OP_CONST32:
        return 4
    if op.op == OP_I64 or op.op == OP_F64:
        return 8
    return op.len


cdef inline void _wop_write(WOp* op, unsigned char* out) noexcept nogil:
    cdef uint32_t ln
    if op.op == OP_CONST32:
        memcpy(out, &op.v.u32, 4)
    elif op.op == OP_I64:
        memcpy(out, &op.v.i64, 8)
    elif op.op == OP_F64:
        memcpy(out, &op.v.d, 8)
    elif op.op == OP_BLOB:
        ln = op.len
        if ln < 254:
            out[0] = <uint8_t>ln
            if ln:
                memcpy(out + 1, op.v.ptr, ln)
            if op.pad:
                memset(out + 1 + ln, 0, op.pad)
        else:
            out[0] = 254
            out[1] = <uint8_t>(ln & 0xFF)
            out[2] = <uint8_t>((ln >> 8) & 0xFF)
            out[3] = <uint8_t>((ln >> 16) & 0xFF)
            memcpy(out + 4, op.v.ptr, ln)
            if op.pad:
                memset(out + 4 + ln, 0, op.pad)
    else:
        if op.len:
            memcpy(out, op.v.ptr, op.len)


cdef int _plan_write(WOp* ops, size_t nops, unsigned char* out) noexcept nogil:
    cdef size_t p = 0
    cdef size_t i
    cdef WOp* op
    for i in range(nops):
        op = &ops[i]
        _wop_write(op, out + p)
        p += _wop_size(op)
    return 0


cdef int _vecsil_write(WOp* op, unsigned char* dst) except -1:
    cdef list pl = <list><PyObject*>op.v.ptr
    cdef uint8_t ek = op.pad
    cdef Py_ssize_t count = <Py_ssize_t>op.len
    cdef Py_ssize_t j
    cdef PyObject* it
    cdef int64_t iv
    cdef uint64_t u
    cdef double dv
    cdef uint32_t bv
    if NC_TL_FT:
        return _vecsil_write_ft(op, dst)
    if ek == K_I64:
        try:
            for j in range(count):
                it = PyList_GET_ITEM(pl, j)
                if not PyLong_Check(<object>it):
                    raise TypeError("tl: Vector<long>: ожидается int, получено %s" % type(<object>it).__name__)
                iv = __Pyx_PyLong_As_int64_t(it)
                memcpy(dst + 8 * j, &iv, 8)
        except OverflowError:
            for j in range(count):
                it = PyList_GET_ITEM(pl, j)
                if not PyLong_Check(<object>it):
                    raise TypeError("tl: Vector<long>: ожидается int, получено %s" % type(<object>it).__name__)
                try:
                    iv = __Pyx_PyLong_As_int64_t(it)
                    memcpy(dst + 8 * j, &iv, 8)
                except OverflowError:
                    u = __Pyx_PyLong_As_uint64_t(it)
                    memcpy(dst + 8 * j, &u, 8)
            return 0
    elif ek == K_I32:
        for j in range(count):
            it = PyList_GET_ITEM(pl, j)
            if not PyLong_Check(<object>it):
                raise TypeError("tl: Vector<int>: ожидается int, получено %s" % type(<object>it).__name__)
            iv = __Pyx_PyLong_As_int64_t(it)
            if iv < -0x80000000LL or iv > 0xFFFFFFFFLL:
                raise OverflowError("tl: значение не помещается в int32")
            memcpy(dst + 4 * j, &iv, 4)
    elif ek == K_BOOL:
        for j in range(count):
            it = PyList_GET_ITEM(pl, j)
            if it == Py_True:
                bv = CONST_BOOL_TRUE
            elif it == Py_False:
                bv = CONST_BOOL_FALSE
            else:
                bv = CONST_BOOL_TRUE if PyObject_IsTrue(<object>it) else CONST_BOOL_FALSE
            memcpy(dst + 4 * j, &bv, 4)
    else:
        for j in range(count):
            it = PyList_GET_ITEM(pl, j)
            dv = __Pyx_PyFloat_AsDouble(it)
            memcpy(dst + 8 * j, &dv, 8)
    return 0


cdef int _vecsil_write_ft(WOp* op, unsigned char* dst) except -1:
    cdef list pl = <list><PyObject*>op.v.ptr
    cdef uint8_t ek = op.pad
    cdef Py_ssize_t count = <Py_ssize_t>op.len
    cdef Py_ssize_t j
    cdef object item
    cdef int64_t iv
    cdef uint64_t u
    cdef double dv
    cdef uint32_t bv
    if ek == K_I64:
        try:
            for j in range(count):
                item = <object>PyList_GET_ITEM(pl, j)
                if not PyLong_Check(item):
                    raise TypeError("tl: Vector<long>: ожидается int, получено %s" % type(item).__name__)
                iv = <int64_t>item
                memcpy(dst + 8 * j, &iv, 8)
        except OverflowError:
            for j in range(count):
                item = <object>PyList_GET_ITEM(pl, j)
                if not PyLong_Check(item):
                    raise TypeError("tl: Vector<long>: ожидается int, получено %s" % type(item).__name__)
                try:
                    iv = <int64_t>item
                    memcpy(dst + 8 * j, &iv, 8)
                except OverflowError:
                    u = <uint64_t>item
                    memcpy(dst + 8 * j, &u, 8)
            return 0
    elif ek == K_I32:
        for j in range(count):
            item = <object>PyList_GET_ITEM(pl, j)
            if not PyLong_Check(item):
                raise TypeError("tl: Vector<int>: ожидается int, получено %s" % type(item).__name__)
            try:
                iv = <int64_t>item
            except OverflowError:
                u = <uint64_t>item
                if u > 0xFFFFFFFF:
                    raise OverflowError("tl: значение не помещается в int32")
                iv = <int64_t>u
            if iv < -0x80000000LL or iv > 0xFFFFFFFFLL:
                raise OverflowError("tl: значение не помещается в int32")
            memcpy(dst + 4 * j, &iv, 4)
    elif ek == K_BOOL:
        for j in range(count):
            item = <object>PyList_GET_ITEM(pl, j)
            bv = CONST_BOOL_TRUE if PyObject_IsTrue(item) else CONST_BOOL_FALSE
            memcpy(dst + 4 * j, &bv, 4)
    else:
        for j in range(count):
            item = <object>PyList_GET_ITEM(pl, j)
            dv = <double>item
            memcpy(dst + 8 * j, &dv, 8)
    return 0


cdef int _plan_write_gil(PackCtx* c, unsigned char* out) except -1:
    cdef size_t p = 0
    cdef size_t i
    cdef WOp* op
    for i in range(c.nops):
        op = &c.ops[i]
        if op.op == OP_VECSIL:
            _vecsil_write(op, out + p)
            p += <size_t>op.len * (8 if op.pad == K_I64 or op.pad == K_DOUBLE else 4)
        else:
            _wop_write(op, out + p)
            p += _wop_size(op)
    return 0


cdef object _pack_impl(object obj):
    cdef TLRegistry reg = _get_registry()
    cdef PackCtx ctx
    cdef bytes out
    cdef unsigned char* buf
    _pc_init(&ctx, reg.s)
    try:
        _plan_value(&ctx, 0, obj)
        out = PyBytes_FromStringAndSize(NULL, <Py_ssize_t>ctx.total)
        buf = <unsigned char*>PyBytes_AS_STRING(out)
        if ctx.has_vecsil:
            _plan_write_gil(&ctx, buf)
        elif ctx.total >= 4096:
            with nogil:
                _plan_write(ctx.ops, ctx.nops, buf)
        else:
            _plan_write(ctx.ops, ctx.nops, buf)
        return out
    finally:
        _pc_free(&ctx)


def pack(obj):
    return _pack_impl(obj)


cdef object _pack_with_header(object msg_id, object seq_no, object length, dict body):
    cdef TLRegistry reg = _get_registry()
    cdef PackCtx ctx
    cdef bytes out
    cdef unsigned char* buf
    cdef int64_t mid, seq
    cdef int32_t slen
    _pc_init(&ctx, reg.s)
    try:
        _plan_value(&ctx, 0, body)
        mid = _conv_i64(msg_id)
        seq = _conv_i32(seq_no)
        slen = <int32_t>ctx.total if length is None else <int32_t>_conv_i32(length)
        out = PyBytes_FromStringAndSize(NULL, 16 + <Py_ssize_t>ctx.total)
        buf = <unsigned char*>PyBytes_AS_STRING(out)
        memcpy(buf, &mid, 8)
        memcpy(buf + 8, &seq, 4)
        memcpy(buf + 12, &slen, 4)
        if ctx.has_vecsil:
            _plan_write_gil(&ctx, buf + 16)
        elif ctx.total >= 4096:
            with nogil:
                _plan_write(ctx.ops, ctx.nops, buf + 16)
        else:
            _plan_write(ctx.ops, ctx.nops, buf + 16)
        return out
    finally:
        _pc_free(&ctx)


cdef enum:
    SL_NONE = 0
    SL_BOOL
    SL_I32
    SL_I64
    SL_F64
    SL_STR
    SL_BYTES
    SL_I128
    SL_I256
    SL_VEC
    SL_OBJ
    SL_VECSI
    SL_VECSB


ctypedef union SVal:
    int64_t i
    double d


ctypedef struct SSlot:
    uint8_t tag
    uint8_t k
    int16_t _r
    int32_t a
    int32_t b
    SVal v


cdef struct ScanCtx:
    SSlot slots_inline[72]
    SSlot* slots
    size_t nslots
    size_t cslots
    bint slots_heap
    const unsigned char* buf
    size_t size
    size_t pos
    Schema* sch
    int err
    size_t err_pos
    uint32_t err_id


cdef int _sc_slot(ScanCtx* c, uint8_t tag) nogil:
    cdef size_t want
    cdef SSlot* ns
    if c.nslots == c.cslots:
        want = c.cslots * 2
        if want == 0:
            want = 72
        if c.slots_heap:
            ns = <SSlot*>realloc(c.slots, sizeof(SSlot) * want)
        else:
            ns = <SSlot*>malloc(sizeof(SSlot) * want)
            if ns != NULL and c.nslots > 0:
                memcpy(ns, c.slots, sizeof(SSlot) * c.nslots)
        if ns == NULL:
            return -1
        c.slots = ns
        c.cslots = want
        c.slots_heap = 1
    c.slots[c.nslots].tag = tag
    c.slots[c.nslots].k = 0
    c.slots[c.nslots]._r = 0
    c.slots[c.nslots].a = 0
    c.slots[c.nslots].b = 0
    c.slots[c.nslots].v.i = 0
    c.nslots += 1
    return 0


cdef inline uint32_t _rd_u32(const unsigned char* p) nogil:
    cdef uint32_t v
    memcpy(&v, p, 4)
    return v


cdef inline int64_t _rd_i64(const unsigned char* p) nogil:
    cdef int64_t v
    memcpy(&v, p, 8)
    return v


cdef int _rd_tlstr(ScanCtx* c, size_t pos, size_t* off, size_t* ln, size_t* nxt) nogil:
    cdef uint8_t b0
    cdef size_t o, l, p
    if pos >= c.size:
        c.err = 1
        c.err_pos = pos
        return -1
    b0 = c.buf[pos]
    if b0 == 254:
        if pos + 4 > c.size:
            c.err = 1
            c.err_pos = pos
            return -1
        l = <size_t>c.buf[pos + 1] | (<size_t>c.buf[pos + 2] << 8) | (<size_t>c.buf[pos + 3] << 16)
        o = pos + 4
    else:
        l = b0
        o = pos + 1
    if o + l > c.size:
        c.err = 1
        c.err_pos = pos
        return -1
    p = o + l
    p = (p + 3) & ~<size_t>3
    if p > c.size:
        c.err = 1
        c.err_pos = pos
        return -1
    off[0] = o
    ln[0] = l
    nxt[0] = p
    return 0


cdef int _scan_fields(ScanCtx* c, TLCtorS* ct) nogil:
    cdef Schema* s = c.sch
    cdef int32_t i
    cdef uint32_t natvals[MAX_NATS]
    cdef TLFieldS* f
    cdef TNode* nd
    cdef uint8_t fk
    cdef uint32_t v32

    memset(natvals, 0, sizeof(natvals))
    for i in range(ct.nfields):
        f = &s.fields[ct.first_field + i]
        nd = &s.nodes[f.tnode]
        fk = nd.kind
        if f.fbits & FB_NAT:
            if c.pos + 4 > c.size:
                c.err = 1
                c.err_pos = c.pos
                return -1
            natvals[f.aux] = _rd_u32(c.buf + c.pos)
            c.pos += 4
            continue
        if f.fbits & FB_COND:
            if (natvals[f.aux] >> f.bit) & 1:
                if fk == K_TRUE:
                    if _sc_slot(c, SL_BOOL) != 0:
                        return -1
                    c.slots[c.nslots - 1].a = 1
                    continue
                if _scan_value(c, f.tnode) != 0:
                    return -1
                continue
            if _sc_slot(c, SL_BOOL if (fk == K_TRUE or fk == K_BOOL) else SL_NONE) != 0:
                return -1
            continue
        if _scan_value(c, f.tnode) != 0:
            return -1
    return 0


cdef int _scan_value(ScanCtx* c, int32_t node) nogil:
    cdef Schema* s = c.sch
    cdef TNode* n = &s.nodes[node]
    cdef uint8_t k = n.kind
    cdef uint32_t cid
    cdef int32_t ci
    cdef uint32_t count
    cdef size_t off, ln, nxt
    cdef size_t i
    cdef size_t elemsz
    cdef uint32_t first
    cdef TLCtorS* ct
    cdef int32_t elem_node
    cdef uint8_t ek

    if k == K_I32:
        if c.pos + 4 > c.size:
            c.err = 1
            c.err_pos = c.pos
            return -1
        if _sc_slot(c, SL_I32) != 0:
            return -1
        c.slots[c.nslots - 1].v.i = <int64_t>(<int32_t>_rd_u32(c.buf + c.pos))
        c.pos += 4
        return 0

    if k == K_I64:
        if c.pos + 8 > c.size:
            c.err = 1
            c.err_pos = c.pos
            return -1
        if _sc_slot(c, SL_I64) != 0:
            return -1
        c.slots[c.nslots - 1].v.i = _rd_i64(c.buf + c.pos)
        c.pos += 8
        return 0

    if k == K_DOUBLE:
        if c.pos + 8 > c.size:
            c.err = 1
            c.err_pos = c.pos
            return -1
        if _sc_slot(c, SL_F64) != 0:
            return -1
        memcpy(&c.slots[c.nslots - 1].v.d, c.buf + c.pos, 8)
        c.pos += 8
        return 0

    if k == K_I128 or k == K_I256:
        elemsz = 16 if k == K_I128 else 32
        if c.pos + elemsz > c.size:
            c.err = 1
            c.err_pos = c.pos
            return -1
        if _sc_slot(c, SL_I128 if k == K_I128 else SL_I256) != 0:
            return -1
        c.slots[c.nslots - 1].a = <int32_t>c.pos
        c.pos += elemsz
        return 0

    if k == K_STR or k == K_BYTES:
        if _rd_tlstr(c, c.pos, &off, &ln, &nxt) != 0:
            return -1
        if _sc_slot(c, SL_STR if k == K_STR else SL_BYTES) != 0:
            return -1
        c.slots[c.nslots - 1].a = <int32_t>off
        c.slots[c.nslots - 1].b = <int32_t>ln
        c.pos = nxt
        return 0

    if k == K_TRUE:
        return 0

    if k == K_BOOL:
        if c.pos + 4 > c.size:
            c.err = 1
            c.err_pos = c.pos
            return -1
        cid = _rd_u32(c.buf + c.pos)
        c.pos += 4
        if cid != CONST_BOOL_TRUE and cid != CONST_BOOL_FALSE:
            c.err = 4
            c.err_pos = c.pos - 4
            c.err_id = cid
            return -1
        if _sc_slot(c, SL_BOOL) != 0:
            return -1
        c.slots[c.nslots - 1].a = 1 if cid == CONST_BOOL_TRUE else 0
        return 0

    if k == K_VEC:
        if not n.bare:
            if c.pos + 4 > c.size:
                c.err = 1
                c.err_pos = c.pos
                return -1
            cid = _rd_u32(c.buf + c.pos)
            c.pos += 4
            if cid != CONST_VECTOR_ID:
                c.err = 2
                c.err_pos = c.pos - 4
                c.err_id = cid
                return -1
        if c.pos + 4 > c.size:
            c.err = 1
            c.err_pos = c.pos
            return -1
        count = _rd_u32(c.buf + c.pos)
        c.pos += 4
        elem_node = n.elem
        ek = s.nodes[elem_node].kind

        if ek == K_I32 or ek == K_I64 or ek == K_DOUBLE or ek == K_I128 or ek == K_I256 or ek == K_BOOL:
            elemsz = 8 if (ek == K_I64 or ek == K_DOUBLE) else (32 if ek == K_I256 else (16 if ek == K_I128 else 4))
            if <size_t>count > (c.size - c.pos) / elemsz:
                c.err = 1
                c.err_pos = c.pos
                return -1
            if _sc_slot(c, SL_VECSI) != 0:
                return -1
            c.slots[c.nslots - 1].k = ek
            c.slots[c.nslots - 1].a = <int32_t>c.pos
            c.slots[c.nslots - 1].b = <int32_t>count
            if ek == K_BOOL:
                for i in range(<size_t>count):
                    if _rd_u32(c.buf + c.pos + i * 4) != CONST_BOOL_TRUE and \
                            _rd_u32(c.buf + c.pos + i * 4) != CONST_BOOL_FALSE:
                        c.err = 4
                        c.err_pos = c.pos + i * 4
                        return -1
            c.pos += <size_t>count * elemsz
            return 0

        if ek == K_STR or ek == K_BYTES:
            if _sc_slot(c, SL_VECSB) != 0:
                return -1
            c.slots[c.nslots - 1].k = ek
            c.slots[c.nslots - 1].a = <int32_t>c.pos
            c.slots[c.nslots - 1].b = <int32_t>count
            for i in range(<size_t>count):
                if _rd_tlstr(c, c.pos, &off, &ln, &nxt) != 0:
                    return -1
                c.pos = nxt
            return 0

        if <size_t>count > (c.size - c.pos) / 4:
            c.err = 1
            c.err_pos = c.pos
            return -1
        if _sc_slot(c, SL_VEC) != 0:
            return -1
        c.slots[c.nslots - 1].b = <int32_t>count
        for i in range(<size_t>count):
            if _scan_value(c, elem_node) != 0:
                return -1
        return 0

    if k == K_OBJ:
        if n.bare:
            if n.ref < 0 or s.types[n.ref].nctors != 1:
                c.err = 5
                c.err_pos = c.pos
                return -1
            ci = s.types[n.ref].first_ctor
            if _sc_slot(c, SL_OBJ) != 0:
                return -1
            c.slots[c.nslots - 1].a = ci
            return _scan_fields(c, &s.ctors[ci])
        if c.pos + 4 > c.size:
            c.err = 1
            c.err_pos = c.pos
            return -1
        cid = _rd_u32(c.buf + c.pos)
        c.pos += 4
        ci = _sch_find_ctor_by_id(s, cid)
        if ci < 0:
            c.err = 3
            c.err_pos = c.pos - 4
            c.err_id = cid
            return -1
        if _sc_slot(c, SL_OBJ) != 0:
            return -1
        c.slots[c.nslots - 1].a = ci
        return _scan_fields(c, &s.ctors[ci])

    if k == K_ANY:
        if c.pos + 4 > c.size:
            c.err = 1
            c.err_pos = c.pos
            return -1
        cid = _rd_u32(c.buf + c.pos)
        if cid == CONST_VECTOR_ID:
            if c.pos + 8 > c.size:
                c.err = 1
                c.err_pos = c.pos
                return -1
            count = _rd_u32(c.buf + c.pos + 4)
            if <size_t>count > (c.size - c.pos - 8) / 4:
                c.err = 1
                c.err_pos = c.pos
                return -1
            c.pos += 8
            if count == 0:
                if _sc_slot(c, SL_VECSI) != 0:
                    return -1
                c.slots[c.nslots - 1].k = K_I32
                c.slots[c.nslots - 1].b = 0
                c.slots[c.nslots - 1].a = <int32_t>c.pos
                return 0
            first = _rd_u32(c.buf + c.pos)
            if _sch_find_ctor_by_id(s, first) >= 0:
                if _sc_slot(c, SL_VEC) != 0:
                    return -1
                c.slots[c.nslots - 1].b = <int32_t>count
                for i in range(<size_t>count):
                    if _scan_value(c, 0) != 0:
                        return -1
                return 0
            if (c.size - c.pos) == <size_t>count * 8:
                if _sc_slot(c, SL_VECSI) != 0:
                    return -1
                c.slots[c.nslots - 1].k = K_I64
                c.slots[c.nslots - 1].a = <int32_t>c.pos
                c.slots[c.nslots - 1].b = <int32_t>count
                c.pos += <size_t>count * 8
                return 0
            if (c.size - c.pos) == <size_t>count * 4:
                if _sc_slot(c, SL_VECSI) != 0:
                    return -1
                c.slots[c.nslots - 1].k = K_I32
                c.slots[c.nslots - 1].a = <int32_t>c.pos
                c.slots[c.nslots - 1].b = <int32_t>count
                c.pos += <size_t>count * 4
                return 0
            c.err = 3
            c.err_pos = c.pos
            c.err_id = first
            return -1
        ci = _sch_find_ctor_by_id(s, cid)
        if ci < 0:
            c.err = 3
            c.err_pos = c.pos
            c.err_id = cid
            return -1
        c.pos += 4
        if _sc_slot(c, SL_OBJ) != 0:
            return -1
        c.slots[c.nslots - 1].a = ci
        return _scan_fields(c, &s.ctors[ci])

    c.err = 5
    c.err_pos = c.pos
    return -1


cdef object _raise_scan_error(ScanCtx* c):
    if c.err == 2:
        raise ValueError("Invalid vector ID: 0x%08x" % c.err_id)
    if c.err == 3:
        raise ValueError("Unknown constructor ID: 0x%08x" % c.err_id)
    if c.err == 4:
        raise ValueError("Invalid Bool constructor: 0x%08x" % c.err_id)
    if c.err == 5:
        raise ValueError("tl: не удалось разобрать значение на позиции %d" % c.err_pos)
    raise ValueError("Parse error at position %d" % c.err_pos)


cdef object _int_from_le(const unsigned char* p, int n):
    cdef bytes b = PyBytes_FromStringAndSize(<const char*>p, n)
    return int.from_bytes(b, "little", signed=True)


cdef inline double _mat_f64(const unsigned char* p):
    cdef double v
    memcpy(&v, p, 8)
    return v


cdef object _decode_str(const unsigned char* p, Py_ssize_t n):
    try:
        return PyUnicode_DecodeUTF8(<const char*>p, n, NULL)
    except UnicodeDecodeError:
        return PyBytes_FromStringAndSize(<const char*>p, n)


cdef object _mat(ScanCtx* c, size_t* cur):
    cdef Schema* s = c.sch
    cdef SSlot* slot = &c.slots[cur[0]]
    cur[0] += 1
    cdef TLCtorS* ct
    cdef TLFieldS* f
    cdef int32_t i
    cdef object d
    cdef object v
    cdef object lst
    cdef size_t pos
    cdef size_t off, ln, nxt
    cdef Py_ssize_t k
    cdef int32_t count
    cdef uint32_t u32

    if slot.tag == SL_OBJ:
        ct = &s.ctors[slot.a]
        d = _PyDict_NewPresized(ct.nfields + 1)
        PyDict_SetItem(d, _UNDERSCORE, <object>ct.py_name)
        for i in range(ct.nfields):
            f = &s.fields[ct.first_field + i]
            if f.fbits & FB_NAT:
                continue
            slot = &c.slots[cur[0]]
            if slot.tag == SL_I32:
                cur[0] += 1
                v = PyLong_FromLong(<long>(<int32_t>slot.v.i))
            elif slot.tag == SL_BOOL:
                cur[0] += 1
                v = True if slot.a else False
            elif slot.tag == SL_NONE:
                cur[0] += 1
                v = None
            elif slot.tag == SL_I64:
                cur[0] += 1
                v = PyLong_FromLongLong(slot.v.i)
            elif slot.tag == SL_F64:
                cur[0] += 1
                v = PyFloat_FromDouble(slot.v.d)
            elif slot.tag == SL_STR:
                cur[0] += 1
                v = _decode_str(c.buf + slot.a, slot.b)
            elif slot.tag == SL_BYTES:
                cur[0] += 1
                v = PyBytes_FromStringAndSize(<const char*>c.buf + slot.a, slot.b)
            else:
                v = _mat(c, cur)
            PyDict_SetItem(d, <object>f.py_name, v)
        return d

    if slot.tag == SL_VEC:
        count = slot.b
        lst = PyList_New(count)
        for k in range(count):
            v = _mat(c, cur)
            Py_INCREF(<PyObject*>v)
            PyList_SetItem(lst, k, v)
        return lst

    if slot.tag == SL_VECSI:
        count = slot.b
        pos = <size_t>slot.a
        lst = PyList_New(count)
        if slot.k == K_I64:
            for k in range(count):
                v = PyLong_FromLongLong(_rd_i64(c.buf + pos + <size_t>k * 8))
                Py_INCREF(<PyObject*>v)
                PyList_SetItem(lst, k, v)
        elif slot.k == K_DOUBLE:
            for k in range(count):
                v = PyFloat_FromDouble(_mat_f64(c.buf + pos + <size_t>k * 8))
                Py_INCREF(<PyObject*>v)
                PyList_SetItem(lst, k, v)
        elif slot.k == K_I128:
            for k in range(count):
                v = _int_from_le(c.buf + pos + <size_t>k * 16, 16)
                Py_INCREF(<PyObject*>v)
                PyList_SetItem(lst, k, v)
        elif slot.k == K_I256:
            for k in range(count):
                v = _int_from_le(c.buf + pos + <size_t>k * 32, 32)
                Py_INCREF(<PyObject*>v)
                PyList_SetItem(lst, k, v)
        elif slot.k == K_BOOL:
            for k in range(count):
                u32 = _rd_u32(c.buf + pos + <size_t>k * 4)
                v = True if u32 == CONST_BOOL_TRUE else False
                Py_INCREF(<PyObject*>v)
                PyList_SetItem(lst, k, v)
        else:
            for k in range(count):
                v = PyLong_FromLong(<long>(<int32_t>_rd_u32(c.buf + pos + <size_t>k * 4)))
                Py_INCREF(<PyObject*>v)
                PyList_SetItem(lst, k, v)
        return lst

    if slot.tag == SL_VECSB:
        count = slot.b
        pos = <size_t>slot.a
        lst = PyList_New(count)
        for k in range(count):
            if _rd_tlstr(c, pos, &off, &ln, &nxt) != 0:
                raise ValueError("tl: повреждённый vector<string> на позиции %d" % pos)
            if slot.k == K_STR:
                v = _decode_str(c.buf + off, ln)
            else:
                v = PyBytes_FromStringAndSize(<const char*>c.buf + off, <Py_ssize_t>ln)
            Py_INCREF(<PyObject*>v)
            PyList_SetItem(lst, k, v)
            pos = nxt
        return lst

    if slot.tag == SL_STR:
        return _decode_str(c.buf + slot.a, slot.b)
    if slot.tag == SL_BYTES:
        return PyBytes_FromStringAndSize(<const char*>c.buf + slot.a, slot.b)
    if slot.tag == SL_I128:
        return _int_from_le(c.buf + slot.a, 16)
    if slot.tag == SL_I256:
        return _int_from_le(c.buf + slot.a, 32)
    if slot.tag == SL_I32:
        return PyLong_FromLong(<long>(<int32_t>slot.v.i))
    if slot.tag == SL_I64:
        return PyLong_FromLongLong(slot.v.i)
    if slot.tag == SL_F64:
        return PyFloat_FromDouble(slot.v.d)
    if slot.tag == SL_BOOL:
        return True if slot.a else False
    return None


cdef object _direct_value(ScanCtx* c, int32_t node):
    cdef Schema* s = c.sch
    cdef TNode* n = &s.nodes[node]
    cdef uint8_t k = n.kind
    cdef uint32_t cid, u32
    cdef int32_t ci
    cdef uint32_t count
    cdef size_t off, ln, nxt
    cdef size_t i
    cdef size_t elemsz
    cdef uint32_t first
    cdef int32_t elem_node
    cdef uint8_t ek
    cdef object lst
    cdef object v
    cdef object body

    if k == K_I32:
        if c.pos + 4 > c.size:
            raise ValueError("Parse error at position %d" % c.pos)
        u32 = _rd_u32(c.buf + c.pos)
        c.pos += 4
        return PyLong_FromLong(<long>(<int32_t>u32))

    if k == K_I64:
        if c.pos + 8 > c.size:
            raise ValueError("Parse error at position %d" % c.pos)
        v = PyLong_FromLongLong(_rd_i64(c.buf + c.pos))
        c.pos += 8
        return v

    if k == K_DOUBLE:
        if c.pos + 8 > c.size:
            raise ValueError("Parse error at position %d" % c.pos)
        v = PyFloat_FromDouble(_mat_f64(c.buf + c.pos))
        c.pos += 8
        return v

    if k == K_I128 or k == K_I256:
        elemsz = 16 if k == K_I128 else 32
        if c.pos + elemsz > c.size:
            raise ValueError("Parse error at position %d" % c.pos)
        v = _int_from_le(c.buf + c.pos, <int>elemsz)
        c.pos += elemsz
        return v

    if k == K_STR:
        if _rd_tlstr_at(c.buf, c.size, c.pos, &off, &ln, &nxt) != 0:
            raise ValueError("Parse error at position %d" % c.pos)
        v = _decode_str(c.buf + off, <Py_ssize_t>ln)
        c.pos = nxt
        return v

    if k == K_BYTES:
        if _rd_tlstr_at(c.buf, c.size, c.pos, &off, &ln, &nxt) != 0:
            raise ValueError("Parse error at position %d" % c.pos)
        v = PyBytes_FromStringAndSize(<const char*>c.buf + off, <Py_ssize_t>ln)
        c.pos = nxt
        return v

    if k == K_TRUE:
        return None

    if k == K_BOOL:
        if c.pos + 4 > c.size:
            raise ValueError("Parse error at position %d" % c.pos)
        cid = _rd_u32(c.buf + c.pos)
        c.pos += 4
        if cid == CONST_BOOL_TRUE:
            return True
        if cid == CONST_BOOL_FALSE:
            return False
        raise ValueError("Invalid Bool constructor: 0x%08x" % cid)

    if k == K_VEC:
        if not n.bare:
            if c.pos + 4 > c.size:
                raise ValueError("Parse error at position %d" % c.pos)
            cid = _rd_u32(c.buf + c.pos)
            c.pos += 4
            if cid != CONST_VECTOR_ID:
                raise ValueError("Invalid vector ID: 0x%08x" % cid)
        if c.pos + 4 > c.size:
            raise ValueError("Parse error at position %d" % c.pos)
        count = _rd_u32(c.buf + c.pos)
        c.pos += 4
        elem_node = n.elem
        ek = s.nodes[elem_node].kind

        if <size_t>count > (c.size - c.pos) / 4:
            raise ValueError("Parse error at position %d" % c.pos)

        if ek == K_I64 or ek == K_I32 or ek == K_DOUBLE or ek == K_I128 or ek == K_I256 or ek == K_BOOL:
            return _direct_vecsi(c, ek, count)

        if ek == K_STR or ek == K_BYTES:
            lst = PyList_New(count)
            for i in range(<size_t>count):
                if _rd_tlstr_at(c.buf, c.size, c.pos, &off, &ln, &nxt) != 0:
                    raise ValueError("Parse error at position %d" % c.pos)
                if ek == K_STR:
                    v = _decode_str(c.buf + off, <Py_ssize_t>ln)
                else:
                    v = PyBytes_FromStringAndSize(<const char*>c.buf + off, <Py_ssize_t>ln)
                Py_INCREF(<PyObject*>v)
                PyList_SetItem(lst, <Py_ssize_t>i, v)
                c.pos = nxt
            return lst

        lst = PyList_New(count)
        for i in range(<size_t>count):
            v = _direct_value(c, elem_node)
            Py_INCREF(<PyObject*>v)
            PyList_SetItem(lst, <Py_ssize_t>i, v)
        return lst

    if k == K_OBJ:
        if n.bare:
            if n.ref < 0 or s.types[n.ref].nctors != 1:
                raise ValueError("tl: bare-тип не мономорфен на позиции %d" % c.pos)
            return _direct_fields(c, &s.ctors[s.types[n.ref].first_ctor])
        if c.pos + 4 > c.size:
            raise ValueError("Parse error at position %d" % c.pos)
        cid = _rd_u32(c.buf + c.pos)
        c.pos += 4
        ci = _sch_find_ctor_by_id(s, cid)
        if ci < 0:
            raise ValueError("Unknown constructor ID: 0x%08x" % cid)
        return _direct_fields(c, &s.ctors[ci])

    if k == K_ANY:
        if c.pos + 4 > c.size:
            raise ValueError("Parse error at position %d" % c.pos)
        cid = _rd_u32(c.buf + c.pos)
        if cid == CONST_VECTOR_ID:
            if c.pos + 8 > c.size:
                raise ValueError("Parse error at position %d" % c.pos)
            count = _rd_u32(c.buf + c.pos + 4)
            if <size_t>count > (c.size - c.pos - 8) / 4:
                raise ValueError("Parse error at position %d" % c.pos)
            c.pos += 8
            if count == 0:
                return PyList_New(0)
            first = _rd_u32(c.buf + c.pos)
            if _sch_find_ctor_by_id(s, first) >= 0:
                lst = PyList_New(count)
                for i in range(<size_t>count):
                    v = _direct_value(c, 0)
                    Py_INCREF(<PyObject*>v)
                    PyList_SetItem(lst, <Py_ssize_t>i, v)
                return lst
            if (c.size - c.pos) == <size_t>count * 8:
                return _direct_vecsi(c, K_I64, count)
            if (c.size - c.pos) == <size_t>count * 4:
                return _direct_vecsi(c, K_I32, count)
            raise ValueError("Unknown constructor ID: 0x%08x" % first)
        ci = _sch_find_ctor_by_id(s, cid)
        if ci < 0:
            raise ValueError("Unknown constructor ID: 0x%08x" % cid)
        c.pos += 4
        return _direct_fields(c, &s.ctors[ci])

    raise ValueError("tl: не удалось разобрать значение на позиции %d" % c.pos)


cdef object _direct_vecsi(ScanCtx* c, uint8_t ek, uint32_t count):
    cdef size_t elemsz = 8 if (ek == K_I64 or ek == K_DOUBLE) else (32 if ek == K_I256 else (16 if ek == K_I128 else 4))
    cdef object lst = PyList_New(count)
    cdef object v
    cdef size_t i
    cdef uint32_t u32
    if <size_t>count > (c.size - c.pos) / elemsz:
        raise ValueError("Parse error at position %d" % c.pos)
    if ek == K_I64:
        for i in range(<size_t>count):
            v = PyLong_FromLongLong(_rd_i64(c.buf + c.pos + i * 8))
            Py_INCREF(<PyObject*>v)
            PyList_SetItem(lst, <Py_ssize_t>i, v)
    elif ek == K_DOUBLE:
        for i in range(<size_t>count):
            v = PyFloat_FromDouble(_mat_f64(c.buf + c.pos + i * 8))
            Py_INCREF(<PyObject*>v)
            PyList_SetItem(lst, <Py_ssize_t>i, v)
    elif ek == K_I128:
        for i in range(<size_t>count):
            v = _int_from_le(c.buf + c.pos + i * 16, 16)
            Py_INCREF(<PyObject*>v)
            PyList_SetItem(lst, <Py_ssize_t>i, v)
    elif ek == K_I256:
        for i in range(<size_t>count):
            v = _int_from_le(c.buf + c.pos + i * 32, 32)
            Py_INCREF(<PyObject*>v)
            PyList_SetItem(lst, <Py_ssize_t>i, v)
    elif ek == K_BOOL:
        for i in range(<size_t>count):
            u32 = _rd_u32(c.buf + c.pos + i * 4)
            if u32 != CONST_BOOL_TRUE and u32 != CONST_BOOL_FALSE:
                raise ValueError("Invalid Bool constructor: 0x%08x" % u32)
            v = True if u32 == CONST_BOOL_TRUE else False
            Py_INCREF(<PyObject*>v)
            PyList_SetItem(lst, <Py_ssize_t>i, v)
    else:
        for i in range(<size_t>count):
            v = PyLong_FromLong(<long>(<int32_t>_rd_u32(c.buf + c.pos + i * 4)))
            Py_INCREF(<PyObject*>v)
            PyList_SetItem(lst, <Py_ssize_t>i, v)
    c.pos += <size_t>count * elemsz
    return lst


cdef object _direct_fields(ScanCtx* c, TLCtorS* ct):
    cdef Schema* s = c.sch
    cdef int32_t i
    cdef uint32_t natvals[MAX_NATS]
    cdef TLFieldS* f
    cdef TNode* nd
    cdef uint8_t fk
    cdef object d
    cdef object v

    memset(natvals, 0, sizeof(natvals))
    d = _PyDict_NewPresized(ct.nfields + 1)
    PyDict_SetItem(d, _UNDERSCORE, <object>ct.py_name)
    for i in range(ct.nfields):
        f = &s.fields[ct.first_field + i]
        if f.fbits & FB_NAT:
            if c.pos + 4 > c.size:
                raise ValueError("Parse error at position %d" % c.pos)
            natvals[f.aux] = _rd_u32(c.buf + c.pos)
            c.pos += 4
            continue
        nd = &s.nodes[f.tnode]
        fk = nd.kind
        if f.fbits & FB_COND:
            if (natvals[f.aux] >> f.bit) & 1:
                if fk == K_TRUE:
                    v = True
                else:
                    v = _direct_value(c, f.tnode)
            else:
                v = False if (fk == K_TRUE or fk == K_BOOL) else None
        else:
            v = _direct_value(c, f.tnode)
        PyDict_SetItem(d, <object>f.py_name, v)
    return d


cdef object _unpack_buf(const unsigned char* buf, size_t size, size_t pos):
    cdef TLRegistry reg = _get_registry()
    cdef ScanCtx ctx
    ctx.slots = ctx.slots_inline
    ctx.nslots = 0
    ctx.cslots = 72
    ctx.slots_heap = 0
    ctx.buf = buf
    ctx.size = size
    ctx.pos = pos
    ctx.sch = reg.s
    ctx.err = 0
    ctx.err_pos = 0
    ctx.err_id = 0
    cdef size_t cur = 0
    cdef object res = None
    try:
        if size >= 4096:
            with nogil:
                _scan_value(&ctx, 0)
            if ctx.err != 0:
                _raise_scan_error(&ctx)
            res = _mat(&ctx, &cur)
        else:
            res = _direct_value(&ctx, 0)
        return res
    finally:
        if ctx.slots_heap and ctx.slots != NULL:
            free(ctx.slots)
        ctx.slots = NULL
        ctx.slots_heap = 0
        ctx.nslots = 0
        ctx.cslots = 0


def unpack(data, pos=0):
    cdef Py_buffer view
    if PyBytes_Check(data):
        return _unpack_buf(<const unsigned char*>PyBytes_AS_STRING(data), <size_t>PyBytes_GET_SIZE(data), <size_t>pos)
    PyObject_GetBuffer(data, &view, PyBUF_SIMPLE)
    try:
        return _unpack_buf(<const unsigned char*>view.buf, <size_t>view.len, <size_t>pos)
    finally:
        PyBuffer_Release(&view)


cdef int _rd_tlstr_at(const unsigned char* buf, size_t size, size_t pos, size_t* off, size_t* ln, size_t* nxt) nogil:
    cdef uint8_t b0
    cdef size_t o, l, p
    if pos >= size:
        return -1
    b0 = buf[pos]
    if b0 == 254:
        if pos + 4 > size:
            return -1
        l = <size_t>buf[pos + 1] | (<size_t>buf[pos + 2] << 8) | (<size_t>buf[pos + 3] << 16)
        o = pos + 4
    else:
        l = b0
        o = pos + 1
    if o + l > size:
        return -1
    p = o + l
    p = (p + 3) & ~<size_t>3
    if p > size:
        return -1
    off[0] = o
    ln[0] = l
    nxt[0] = p
    return 0


cdef class CoreMessage:
    cdef public object msg_id
    cdef public object seq_no
    cdef public object length
    cdef public object body

    ID = CONST_COREMESSAGE_ID

    def __init__(self, msg_id, seq_no, length, body):
        self.msg_id = msg_id
        self.seq_no = seq_no
        self.length = length
        self.body = body

    @staticmethod
    def read(data, pos=0):
        return _coremessage_read_py(data, pos)

    def write(self):
        cdef object body = self.body
        cdef bytes out
        cdef unsigned char* buf
        cdef int64_t mid, seq
        cdef int32_t slen
        cdef Py_ssize_t blen
        cdef const char* src
        if PyBytes_Check(body):
            blen = PyBytes_GET_SIZE(body)
            src = PyBytes_AS_STRING(body)
        elif PyByteArray_Check(body):
            blen = PyByteArray_GET_SIZE(body)
            src = PyByteArray_AS_STRING(body)
        elif PyDict_Check(body):
            return _pack_with_header(self.msg_id, self.seq_no, self.length, body)
        else:
            raise TypeError("tl: CoreMessage.body должен быть bytes или dict, получено %s" % type(body).__name__)
        mid = _conv_i64(self.msg_id)
        seq = _conv_i32(self.seq_no)
        slen = <int32_t>blen if self.length is None else <int32_t>_conv_i32(self.length)
        out = PyBytes_FromStringAndSize(NULL, 16 + blen)
        buf = <unsigned char*>PyBytes_AS_STRING(out)
        memcpy(buf, &mid, 8)
        memcpy(buf + 8, &seq, 4)
        memcpy(buf + 12, &slen, 4)
        if blen:
            memcpy(buf + 16, src, blen)
        return out

    def __repr__(self):
        return "CoreMessage(msg_id=%r, seq_no=%r, length=%r, body=%r)" % (self.msg_id, self.seq_no, self.length, self.body)


cdef object _tl_get(const unsigned char* buf, size_t size, size_t pos):
    cdef uint32_t cid
    cdef uint32_t count
    cdef size_t off, ln, nxt
    cdef object payload, dec, body
    cdef list msgs
    cdef CoreMessage msg
    cdef int64_t msg_id, req_msg_id
    cdef int32_t seq_no, length
    cdef size_t end

    if pos + 4 > size:
        raise ValueError("tl: буфер слишком мал (нужен constructor id)")
    cid = _rd_u32(buf + pos)

    if cid == CONST_GZIP_ID:
        if _rd_tlstr_at(buf, size, pos + 4, &off, &ln, &nxt) != 0:
            raise ValueError("tl: повреждённый gzip_packed на позиции %d" % pos)
        payload = PyBytes_FromStringAndSize(<const char*>buf + off, <Py_ssize_t>ln)
        dec = _gzip_decompress(payload)
        return _tl_get(<const unsigned char*>PyBytes_AS_STRING(dec), <size_t>PyBytes_GET_SIZE(dec), 0)

    if cid == CONST_MSGCONTAINER_ID:
        if pos + 8 > size:
            raise ValueError("tl: буфер слишком мал для msg_container")
        count = _rd_u32(buf + pos + 4)
        if <size_t>count > (size - pos - 8) / 16:
            raise ValueError("tl: msg_container: счётчик больше данных")
        pos += 8
        msgs = []
        while count > 0:
            if pos + 16 > size:
                raise ValueError("tl: буфер слишком мал для message (позиция %d)" % pos)
            msg_id = _rd_i64(buf + pos)
            memcpy(&seq_no, buf + pos + 8, 4)
            memcpy(&length, buf + pos + 12, 4)
            if length < 0 or pos + 16 + <size_t>length > size:
                raise ValueError("tl: message.length больше данных (позиция %d)" % pos)
            end = pos + 16 + <size_t>length
            body = _tl_get(buf, end, pos + 16)
            msg = CoreMessage(PyLong_FromLongLong(msg_id), seq_no, length, body)
            msgs.append(msg)
            pos = end
            count -= 1
        return {"_": "msg_container", "messages": msgs}

    if cid == CONST_COREMESSAGE_ID:
        if pos + 20 > size:
            raise ValueError("tl: буфер слишком мал для message")
        msg_id = _rd_i64(buf + pos + 4)
        memcpy(&seq_no, buf + pos + 12, 4)
        memcpy(&length, buf + pos + 16, 4)
        if length < 0 or pos + 20 + <size_t>length > size:
            raise ValueError("tl: message.length больше данных")
        body = _tl_get(buf, pos + 20 + <size_t>length, pos + 20)
        return CoreMessage(PyLong_FromLongLong(msg_id), seq_no, length, body)

    if cid == CONST_RPCRESULT_ID:
        if pos + 12 > size:
            raise ValueError("tl: буфер слишком мал для rpc_result")
        req_msg_id = _rd_i64(buf + pos + 4)
        return {
            "_": "rpc_result",
            "req_msg_id": PyLong_FromLongLong(req_msg_id),
            "result": _tl_get(buf, size, pos + 12),
        }

    return _unpack_buf(buf, size, pos)


cdef tuple _coremessage_read(const unsigned char* buf, size_t size, size_t pos):
    cdef int64_t msg_id
    cdef int32_t seq_no, length
    cdef object body
    if pos + 16 > size:
        raise ValueError("tl: буфер слишком мал для message (позиция %d)" % pos)
    msg_id = _rd_i64(buf + pos)
    memcpy(&seq_no, buf + pos + 8, 4)
    memcpy(&length, buf + pos + 12, 4)
    if length < 0 or pos + 16 + <size_t>length > size:
        raise ValueError("tl: message.length больше данных (позиция %d)" % pos)
    body = _tl_get(buf, pos + 16 + <size_t>length, pos + 16)
    return (CoreMessage(PyLong_FromLongLong(msg_id), seq_no, length, body), pos + 16 + <size_t>length)


def _coremessage_read_py(data, pos=0):
    cdef Py_buffer view
    cdef tuple r
    if PyBytes_Check(data):
        r = _coremessage_read(<const unsigned char*>PyBytes_AS_STRING(data), <size_t>PyBytes_GET_SIZE(data), <size_t>pos)
        return r[0]
    if PyByteArray_Check(data) or isinstance(data, memoryview):
        PyObject_GetBuffer(data, &view, PyBUF_SIMPLE)
        try:
            r = _coremessage_read(<const unsigned char*>view.buf, <size_t>view.len, <size_t>pos)
            return r[0]
        finally:
            PyBuffer_Release(&view)
    data = data.read()
    r = _coremessage_read(<const unsigned char*>PyBytes_AS_STRING(<bytes>data), <size_t>PyBytes_GET_SIZE(<bytes>data), 0)
    return r[0]


cdef class MsgContainer:
    cdef public object messages

    ID = CONST_MSGCONTAINER_ID

    def __init__(self, messages):
        self.messages = messages

    @staticmethod
    def read(data, pos=0):
        obj = get_tl_object(data[pos:] if pos else data)
        if isinstance(obj, dict) and obj.get("_") == "msg_container":
            return obj
        raise ValueError("tl: данные не являются msg_container")

    def write(self):
        cdef list msgs = <list>self.messages if PyList_Check(self.messages) else list(self.messages)
        cdef Py_ssize_t n = len(msgs)
        cdef Py_ssize_t i
        cdef object body
        cdef list bodies = []
        cdef Py_ssize_t blen
        cdef size_t total = 8
        cdef bytes out
        cdef unsigned char* buf
        cdef int64_t mid, seq
        cdef int32_t slen
        cdef CoreMessage m
        cdef uint32_t cnt
        cdef size_t p
        cdef const char* src

        for i in range(n):
            m = msgs[i]
            body = m.body
            if PyDict_Check(body):
                body = pack(body)
            elif not (PyBytes_Check(body) or PyByteArray_Check(body)):
                raise TypeError("tl: сообщение #%d: body должен быть bytes или dict" % i)
            bodies.append(body)
            total += 16 + <size_t>(PyBytes_GET_SIZE(body) if PyBytes_Check(body) else PyByteArray_GET_SIZE(body))

        out = PyBytes_FromStringAndSize(NULL, <Py_ssize_t>total)
        buf = <unsigned char*>PyBytes_AS_STRING(out)
        cnt = CONST_MSGCONTAINER_ID
        memcpy(buf, &cnt, 4)
        cnt = <uint32_t>n
        memcpy(buf + 4, &cnt, 4)
        p = 8
        for i in range(n):
            m = msgs[i]
            body = bodies[i]
            if PyBytes_Check(body):
                blen = PyBytes_GET_SIZE(body)
                src = PyBytes_AS_STRING(body)
            else:
                blen = PyByteArray_GET_SIZE(body)
                src = PyByteArray_AS_STRING(body)
            mid = _conv_i64(m.msg_id)
            seq = _conv_i32(m.seq_no)
            slen = <int32_t>blen if m.length is None else <int32_t>_conv_i32(m.length)
            memcpy(buf + p, &mid, 8)
            memcpy(buf + p + 8, &seq, 4)
            memcpy(buf + p + 12, &slen, 4)
            p += 16
            if blen:
                memcpy(buf + p, src, blen)
                p += blen
        return out


def get_tl_object(data, pos=0):
    cdef Py_buffer view
    if PyBytes_Check(data):
        return _tl_get(<const unsigned char*>PyBytes_AS_STRING(data), <size_t>PyBytes_GET_SIZE(data), <size_t>pos)
    PyObject_GetBuffer(data, &view, PyBUF_SIMPLE)
    try:
        return _tl_get(<const unsigned char*>view.buf, <size_t>view.len, <size_t>pos)
    finally:
        PyBuffer_Release(&view)


cdef class TLParser:
    def pack(self, value):
        return pack(value)

    def unpack(self, data):
        return unpack(data)


load_schema()
