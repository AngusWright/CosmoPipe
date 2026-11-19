"""Behaviour-preserving alternative to ldac.py.

Original LDAC utilities by Douglas Applegate and Thomas Erben (2013).
Keep the original table rebuilding, FITS conversions, and error behaviour;
optimise only lookup/allocation overhead. Public table lists and FITS HDUs
remain mutable, so no persistent name caches are used.
"""

import sys

import astropy.io.fits as aif
import numpy


class LDACCat(object):
    """Represent an LDAC catalogue."""

    def __init__(self, cat=None):
        self.ldactables = []
        self.header = None
        if cat != None:
            if type(cat) == str:
                hdulist = aif.open(cat)
                for hdu in hdulist:
                    if isinstance(hdu, aif.PrimaryHDU):
                        self.header = hdu.header
                    if isinstance(hdu, aif.BinTableHDU):
                        self.ldactables.append(LDACTable(hdu))

    def __len__(self):
        return len(self.ldactables)

    def __getitem__(self, tablename):
        # The original returns the last matching table, including duplicates.
        for table in reversed(self.ldactables):
            if table.hdu.name == tablename:
                return table
        return None

    def __setitem__(self, name, table):
        if isinstance(table, LDACTable):
            exists = False
            for i in range(len(self.ldactables)):
                if self.ldactables[i].hdu.name == name:
                    self.ldactables[i] = table
                    exists = True
            if exists == False:
                table.setname(name)
                self.ldactables.append(table)

    def tables(self):
        return [table.hdu.name for table in self.ldactables]

    def __iter__(self):
        return iter(self.ldactables)

    def __contains__(self, tablename):
        for table in self.ldactables:
            name = table.hdu.name
            if name is tablename or name == tablename:
                return True
        return False

    def __add__(a, b):
        # Retain the legacy implementation, including its unsupported-cat errors.
        if len(list(a.keys())) != len(list(b.keys())):
            print("Tables do not have the same number of columns / keywords!")
            print("First table has " + str(len(list(a.keys()))) +
                  " colums / keywords.")
            print("Second table has " + str(len(list(b.keys()))) +
                  " colums / keywords.")
            return None
        for i in range(len(list(a.keys()))):
            if (list(a.keys())[i] in b) == False:
                print("Key " + str(list(a.keys())[i]) +
                      " is not present in the second table!")
                return None
        arows = a.hdu.data.shape[0]
        brows = b.hdu.data.shape[0]
        nrows = arows + brows
        hdu = aif.BinTableHDU.from_columns(a.hdu.columns, nrows=nrows)
        for i in list(a.keys()):
            hdu.data.field(i)[:arows] = a.hdu.data.field(i)
            hdu.data.field(i)[arows:] = b.hdu.data.field(i)
        hdu.header = a.hdu.header
        hdu.header.update('NAXIS2', nrows)
        hdu.columns = a.hdu.columns
        hdu.name = a.hdu.name
        return LDACTable(hdu)

    def has_table(self, tablename):
        return self.__contains__(tablename)

    def add_history(self, keyvalue):
        if self.header is None:
            self.header = aif.Header()
        self.header.add_history('')
        self.header.add_history(keyvalue)

    def saveas(self, filename, clobber=False):
        primaryHDU = aif.PrimaryHDU(header=self.header)
        hdulist = aif.HDUList([primaryHDU])
        for table in self.ldactables:
            if table.update == 1:
                table._update()
            hdulist.append(table.hdu)
        hdulist.writeto(filename, overwrite=clobber)


class LDACTable(object):
    """Represent an LDAC table, retaining the original deferred-update contract."""

    def __init__(self, hdu=None):
        if hdu is None:
            self.hdu = aif.BinTableHDU()
            self.hdu.data = None
            self.hdu.name = "DEFAULT"
        else:
            self.hdu = hdu
        self.update = 0

    def __len__(self):
        if self.update == 1:
            self._update()
        # Current Astropy exposes an integer; older PyFITS exposed a method.
        size = self.hdu.size
        if callable(size):
            # Preserve the old method/fallback behaviour on legacy HDU objects.
            try:
                if self.hdu.size() == 0:
                    return 0
                return len(self.hdu.data)
            except:
                if self.hdu.size == 0:
                    return 0
                return len(self.hdu.data)
        if size == 0:
            return 0
        return len(self.hdu.data)

    def __getitem__(self, key):
        if self.update == 1:
            self._update()
        keytype = type(key)
        if keytype == int or keytype == slice:
            return self.hdu.data[key]
        if keytype == str:
            startind = key.find("(")
            endind = key.find(")")
            if startind > 0 and endind > 0:
                keyname = key[:startind]
                keyindex = int(key[startind + 1:endind]) - 1
                try:
                    return self.hdu.data.field(keyname)[:, keyindex]
                except AttributeError:
                    raise KeyError(key)
            else:
                try:
                    return self.hdu.data.field(key)
                except AttributeError:
                    raise KeyError(key)
        raise TypeError

    def __setitem__(self, key, val):
        if type(key) == str:
            if self.hdu.data is None or len(val) == self.hdu.data.size:
                if self.__contains__(key) == True:
                    self.hdu.data.field(key)[:] = val
                else:
                    colformat = ""
                    if numpy.issubdtype(val.dtype, float) == True:
                        colformat = "1E"
                    if numpy.issubdtype(val.dtype, numpy.float64) == True:
                        colformat = "1D"
                    if numpy.issubdtype(val.dtype, numpy.float32) == True:
                        colformat = "1E"
                    if numpy.issubdtype(val.dtype, int) == True:
                        colformat = "1J"
                    if numpy.issubdtype(val.dtype, str) == True:
                        colformat = str(numpy.max(numpy.char.str_len(val))) + "A"
                    newcolumn = aif.Column(name=key, format=colformat, array=val)
                    self.hdu.columns = self.hdu.columns + aif.ColDefs([newcolumn])
                    self.update = 1

    def __delitem__(self, key):
        if self.__contains__(key):
            self.hdu.columns.del_col(key)
            self.update = 1

    def _update(self):
        newtabhdu = aif.BinTableHDU.from_columns(self.hdu.columns)
        newtabhdu.name = self.hdu.name
        self.hdu = newtabhdu
        self.update = 0

    def keys(self):
        if self.update == 1:
            self._update()
        return self.hdu.columns.names

    def __iter__(self):
        if self.update == 1:
            self._update()
        return self.hdu.data.__iter__()

    def __contains__(self, item):
        if self.update == 1:
            self._update()
        # keys() already returns a list; do not copy it on every membership test.
        return item in self.keys()

    def has_key(self, key):
        return self.__contains__(key)

    def filter(self, mask):
        if self.update == 1:
            self._update()
        return LDACTable(aif.BinTableHDU(data=self.hdu.data[mask],
                                      header=self.hdu.header))

    def setname(self, name):
        self.hdu.name = name

    def saveas(self, filename, clobber=False):
        if self.update == 1:
            self._update()
        self.hdu.writeto(filename, overwrite=clobber)


def openObjects(hdulist, table='OBJECTS'):
    tablehdu = None
    for hdu in hdulist:
        try:
            if table == hdu.header['EXTNAME']:
                tablehdu = hdu
        except KeyError:
            pass
    if tablehdu is None:
        print("Table %s not present in catalogue %s" % (table, hdulist.filename()))
        print("Creating an empty LDAC table")
    return LDACTable(tablehdu)


def openObjectFile(filename, table='OBJECTS'):
    hdulist = aif.open(filename)
    if hdulist is None:
        return None
    return openObjects(hdulist, table)
