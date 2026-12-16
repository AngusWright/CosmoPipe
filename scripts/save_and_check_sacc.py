# ----------------------------------------------------------------
# Creates a sacc file from input data vectors, redshift distributions and covariance matrices
# sacc file is a glorified fits file that cosmosis can read and use for likelihood estimation.
# The current code can create sacc files for 3x2pt+1 for COSEBIs, Bandpowers and 2PCFs.
# ----------------------------------------------------------------


# import sys
# import collections as clt
import numpy as np
import os
from argparse import ArgumentParser
import sacc
from astropy.io import fits


sacc_map = {
    "cosebis": {
        "NN": "galaxy_density_cosebi",
        "NE": "galaxy_shearDensity_cosebi_e",
        "NB": "galaxy_shearDensity_cosebi_b",
        "EE": "galaxy_shear_cosebi_ee",
        "BB": "galaxy_shear_cosebi_bb",
    },
    "bandpowers": {
        "NN": "galaxy_density_cl",
        "NE": "galaxy_shearDensity_cl_e",
        "NB": "galaxy_shearDensity_cl_b",
        "EE": "galaxy_shear_cl_ee",
        "BB": "galaxy_shear_cl_bb",
    },
    "2pcf": {
        "NN": "galaxy_density_xi",
        "NE": "galaxy_shearDensity_xi_t",
        "NB": "galaxy_shearDensity_xi_x",
        "EE": "galaxy_shear_xi_plus",
        "BB": "galaxy_shear_xi_minus",
    },
}

tracer_map = {
        "NN": ("lens", "lens"),
        "NE": ("source", "lens"),
        "NB": ("source", "lens"),
        "EE": ("source", "source"),
        "BB": ("source", "source"),
}

def plot_2pt(sacc_data, statistic, type, plotdir):
    import matplotlib.pyplot as plt
    # Now another plot of the second data set that we saved and loaded
    stats_name = sacc_map[statistic][type]
    x_name = 'theta' if statistic == '2pcf' else 'ell' if statistic == 'bandpowers' else 'n'
    if stats_name not in sacc_data.get_data_types():
        print(f"Skipping plot for {stats_name}, not in data")
    else:
        for b1, b2 in sacc_data.get_tracer_combinations(stats_name):
            x, y, covmat = sacc_data._get_2pt(stats_name, b1, b2, return_cov=True, angle_name=x_name)
            plt.errorbar(x, y, yerr=covmat.diagonal()**0.5, fmt='.', label=f'{b1}-{b2}')
            #plt.plot(x, y, label=f'{b1}-{b2}')
            if statistic == '2pcf':
                plt.xscale('log')
                plt.yscale('log')
            elif statistic == 'bandpowers':
                plt.xscale('log')
                plt.yscale('log')
            elif statistic == 'cosebis':
                plt.xscale('linear')
                plt.yscale('linear')
    
            plt.legend()
            plt.xlabel(x_name)
            plt.ylabel(stats_name)
            
        plt.savefig(os.path.join(plotdir, f'{statistic}_{type}.png'))
        plt.clf()
        plt.close()

def plot_1pt(sacc_data, plotdir):
    import matplotlib.pyplot as plt
    # Now another plot of the second data set that we saved and loaded
    for b in sacc_data.get_tracer_combinations('galaxy_stellarmassfunction'):
        ind = sacc_data.indices('galaxy_stellarmassfunction', (b,))
        y = np.array(sacc_data.mean[ind])
        x = np.array(sacc_data._get_tags_by_index(['mass'], ind)[0])
        covmat = sacc_data.covariance.get_block(ind)
        plt.errorbar(x, y, yerr=covmat.diagonal()**0.5, fmt='.', label=b)
        #plt.plot(x, y, label=b)
        plt.xscale('log')
        plt.yscale('log')
    plt.savefig(os.path.join(plotdir, 'smf.png'))
    plt.clf()
    plt.close()

def plot_nz(sacc_data, plotdir):
    import matplotlib.pyplot as plt
    # Now another plot of the second data set that we saved and loaded
    previous_bin_name = ''
    for bin in sacc_data.tracers.keys():
        bin_name ,bin_number = bin.split('_', )
        tracer = sacc_data.get_tracer(bin)
        # ind = sacc_data.indices('NZ', (bin,))
        z = tracer.z
        nz = tracer.nz
        # y = np.array(sacc_data.mean[ind])
        # x = np.array(sacc_data._get_tags_by_index(['z'], ind)[0])
        plt.xscale('linear')
        plt.yscale('linear')
        if bin_name !=  previous_bin_name and previous_bin_name:
            plt.legend()
            plt.savefig(plotdir+'/nz_'+previous_bin_name+'.pdf')
            plt.clf()
        
        plt.plot(z, nz, label=bin)
        plt.xscale('linear')
        plt.yscale('linear')
        plt.xlabel('z')
        plt.ylabel('n(z)')
        previous_bin_name = bin_name

    plt.legend()
    plt.savefig(plotdir+'/nz_'+bin_name+'.pdf')
    plt.clf()
    plt.close()
            
def set_ang_bins(min_val, max_val, n, statistic):
    if statistic == 'cosebis':
        return np.arange(n) + 1.0
    if statistic in ['bandpowers', '2pcf']:
        return np.logspace(np.log10(min_val), np.log10(max_val), 2 * n + 1)[1::2] # I guess this picks bin centers? Keeping this as it is for consistency with wraper_twopoint2.py
    raise ValueError(f"Unknown statistic: {statistic}")
        
def set_pairs(n1, n2, type=None):
    if type == 'auto':
        return n1, [(i, i) for i in range(n1)]
    elif type == 'all':
        return n1 * n2, [(i, j) for i in range(n1) for j in range(n2)]
    else:
        return n1 * (n2 + 1) // 2, [(i, j) for i in range(n1) for j in range(i, n2)]
    
def add_nz(sacc_data, nz_files, name):
    # nz can be in txt file or fits file!
    for i, nz_file in enumerate(nz_files):
        # Load n(z)
        if nz_file.endswith('.fits'):
            data = fits.getdata(nz_file, 1)
            z = data.field(0)
            nz = data.field(1)
        else:
            z, nz = np.loadtxt(nz_file).T
    
        # Sacc wants bin centers, whereas this file as bin edges, so convert
        z += 0.5*(z[1]-z[0])
        sacc_data.add_tracer('NZ', f'{name}_{i}', z, nz)
                    
def add_2pt_points(sacc_data, statistic, type, auto, n1, n2, min_val, max_val, nangle, values):
    npairs, pair_list = set_pairs(n1, n2, auto)
    angles = set_ang_bins(min_val, max_val, nangle, statistic)

    bin_idx = 0
    for i, j in pair_list:
        for ang_idx in range(nangle):
            angle = angles[ang_idx]
            value = values[bin_idx]
            tracers = (f"{tracer_map[type][0]}_{i}", f"{tracer_map[type][1]}_{j}")
            dt = sacc_map[statistic][type]

            kwargs = {
                'n': angle,
                'n_bin': ang_idx + 1
            } if statistic == "cosebis" else {
                'ell': angle,
                'ell_bin': ang_idx + 1
            } if statistic == "bandpowers" else {
                'theta': angle,
                'theta_bin': ang_idx + 1
            }

            sacc_data.add_data_point(dt, tracers, value, **kwargs)
            bin_idx += 1
                
# #[MA]   make this into the same format as the others or the others into the same format as this 
def add_1pt_points(sacc_data, files):
    dt = "galaxy_stellarmassfunction"
    grid_resolution = 10000  # Number of points in mass grid for window functions

    for i, file in enumerate(files):

        tracer_name = f"obs_{i}"

        mass, value, extra = np.loadtxt(file).T

        # Bin edges
        log_mass = np.log10(mass)

        # Compute log bin edges
        dlog = log_mass[1] - log_mass[0]
        log_mass_min = log_mass - 0.5 * dlog
        log_mass_max = log_mass + 0.5 * dlog

        # Mass grid for window functions
        log_grid = np.linspace(log_mass_min.min(), log_mass_max.max(), grid_resolution)

        mass_grid = 10**log_grid 

        # Window array
        w = np.zeros((len(mass), grid_resolution))

        # Build windows
        for j in range(len(mass)):
            in_bin = np.where(
                (log_grid >= log_mass_min[j]) &
                (log_grid <  log_mass_max[j])
            )[0]
            w[j, in_bin] = 1.0
        w /= w.sum(axis=1)[:, None]  # Normalize
        window = sacc.Window(values=mass_grid, weight=w.T)

        # Currently puts each OBS in a new extention instead of putting them all together like we normally do
        # Add data points
        for j, (lm, lmmin, lmmax, v) in enumerate(
            zip(log_mass, log_mass_min, log_mass_max, value)
        ):
            # sacc_data.add_data_point(dt, tracers, value, **kwargs)
            sacc_data.add_data_point(
                dt, (tracer_name,), v,
                mass=10**lm,
                mass_min=10**lmmin,
                mass_max=10**lmmax,
                window=window,
                window_ind=j
            )



#[MA]   make this into the same format as the others or the others into the same format as this 
# def add_1pt_points(sacc_data, file):
#     dt = "galaxy_stellarmassfunction"
#     grid_resolution = 10000  # Number of points in mass grid for window functions

#     tracer_name = f"obs_{i}"

#     mass, value, extra = np.loadtxt(file).T

#     # Bin edges
#     log_mass = np.log10(mass)

#     # Compute log bin edges
#     dlog = log_mass[1] - log_mass[0]
#     log_mass_min = log_mass - 0.5 * dlog
#     log_mass_max = log_mass + 0.5 * dlog

#     # Mass grid for window functions
#     log_grid = np.linspace(log_mass_min.min(), log_mass_max.max(), grid_resolution)

#     mass_grid = 10**log_grid 

#     # Window array
#     w = np.zeros((len(mass), grid_resolution))

#     # Build windows
#     for j in range(len(mass)):
#         in_bin = np.where(
#             (log_grid >= log_mass_min[j]) &
#             (log_grid <  log_mass_max[j])
#         )[0]
#         w[j, in_bin] = 1.0
#     w /= w.sum(axis=1)[:, None]  # Normalize
#     window = sacc.Window(values=mass_grid, weight=w.T)

#     # Add data points
#     for j, (lm, lmmin, lmmax, v) in enumerate(
#         zip(log_mass, log_mass_min, log_mass_max, value)
#     ):
#         sacc_data.add_data_point(
#             dt, (tracer_name,), v,
#             mass=10**lm,
#             mass_min=10**lmmin,
#             mass_max=10**lmmax,
#             window=window,
#             window_ind=j
#         )

def process_2pt_data(mode, nangle, min_val, max_val, n1, n2, datavec_files, statistic, sacc_data, auto=None):
    if len(datavec_files) not in [1, 2]:
        raise ValueError(f"Expect 1 or 2 files for {mode}, got {len(datavec_files)}")

    datavec = list(np.genfromtxt(datavec_files[0]))
    # datavec_no_mbias = list(np.genfromtxt(datavec_files[1])) if len(datavec_files) == 2 else []

    nbins = set_pairs(n1, n2, auto)[0]
    has_b_modes = len(datavec) == 2 * nangle * nbins

    if has_b_modes:
        mode_b = 'NB' if mode == 'NE' else 'BB'
        vec_e = datavec[:(nangle * nbins)]
        vec_b = datavec[(nangle * nbins):]
        add_2pt_points(sacc_data, statistic, mode, auto, n1, n2, min_val, max_val, nangle, vec_e)
        add_2pt_points(sacc_data, statistic, mode_b, auto, n1, n2, min_val, max_val, nangle, vec_b)

        # if datavec_no_mbias:
        #     vec_e_no = datavec_no_mbias[:(nangle * nbins)]
        #     vec_b_no = datavec_no_mbias[(nangle * nbins):]
        #     add_2pt_points(sacc_data_no_mbias, statistic, mode, auto, n1, n2, min_val, max_val, nangle, vec_e_no)
        #     add_2pt_points(sacc_data_no_mbias, statistic, mode_b, auto, n1, n2, min_val, max_val, nangle, vec_b_no)
    else:
        add_2pt_points(sacc_data, statistic, mode, auto, n1, n2, min_val, max_val, nangle, datavec)
        # if datavec_no_mbias:
        #     add_2pt_points(sacc_data_no_mbias, statistic, mode, auto, n1, n2, min_val, max_val, nangle, datavec_no_mbias)


def add_extname_data(filename):
    # sacc does not write EXTNAME for data extensions. Add the name manually.
    with fits.open(filename, mode='update') as f:
        for hdu in f[1:]:
            h = hdu.header
            if h.get('SACCTYPE') == 'data' and not hdu.name:
                hdu.name = f"data:{h['SACCNAME']}"

if __name__ == "__main__":

# !!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!
# [MA] IMPORTANT the nombias sacc file is incorrect. There is only one inout option and this should not be used here!!!!
# !!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!

    parser = ArgumentParser(description='Construct a cosmosis sacc file with data vector, nz and covariance matrix. Can be used for likelihood analysis')

    # which 3x2pt+1 stats should we use for the sacc file?
    parser.add_argument("--mode", dest="mode",nargs='+',type=str,
        help="Will produce a sacc file for the list statistis given here. Choose at least one of (NN, NE, EE, OBS). Note the order does not matter. We will always use this: (NN, NE, EE, OBS) and skip the ones that are not named. Make sure that your covariance matches this order and the exact modes that you have asked for.",required=True)
    
    # which type of statistics should be use? 
    parser.add_argument("-s", "--statistic", dest="statistic", type=str, required=True, choices = ['cosebis','cosebis_dimless','bandpowers','2pcf','2pcfEB'],
        help="2pt statistic, choose from: cosebis, cosebis_dimless, bandpowers, xipm")
    
    # Read in datavector file names
    parser.add_argument("--datavector_ee", dest="datavector_ee",nargs='*',
        help="Full input file names for the cosmic shear data vector. Give one file for all, starting with E (xi_p) and then B (xi_m). The tomographic bin order should match the covariance.", metavar="datavector_ee",required=False, default=None, const=None)
    parser.add_argument("--datavector_ne", dest="datavector_ne",nargs='*',
        help="Full input file names for the GGL data vector. Give one file for all, starting with E (gamma_t) and then B (gamma_x). The tomographic bin order should match the covariance.", metavar="datavector_ne",required=False, default=None, const=None)
    parser.add_argument("--datavector_nn", dest="datavector_nn",nargs='*',
        help="Full input file names for the galaxy clustering data vector. Give one file for all. The tomographic bin order should match the covariance.", metavar="datavector_nn",required=False, default=None, const=None)
    parser.add_argument("--datavector_galobs", dest="datavector_galobs",nargs='*',
        help="Full input file name for stellar mass function, give one file for all. The tomographic bin order should match the covariance.", metavar="datavector_galobs",required=False, default=None, const=None)
    
    # Read in covariance file name this needs to match what
    parser.add_argument("--covariance", dest="covarianceFile",nargs=1,
        help="Full input file name for the covariance matrix. For 3x2pt+1 we expect this order NN, NE, EE, OBS but omissions are allowed. Make sure this matches the modes you've asked for.",required=True)

    # Read in n redshift distribuion files. Use the length of the input to calculate the number of tomo bins
    parser.add_argument("--nzsource", dest="nzlist_source",nargs='*',type=str,
        help="File names for Nz per tomographic bin. Make sure to give them in order from 1 to n. Can be fits or text files, but assumes that z is the lower edge of the redshift bin and the binning is linear.",required=False, default=None, const=None)
    parser.add_argument("--nzlens", dest="nzlist_lens",nargs='*',type=str,
        help="File names for Nz per tomographic bin. Make sure to give them in order from 1 to n. Can be fits or text files, but assumes that z is the lower edge of the redshift bin and the binning is linear.",required=False, default=None, const=None)
    parser.add_argument("--nzobs", dest="nzlist_obs",nargs='*',type=str,
        help="File names for Nz per tomographic bin. Make sure to give them in order from 1 to n. Can be fits or text files, but assumes that z is the lower edge of the redshift bin and the binning is linear.",required=False, default=None, const=None)

    # parser.add_argument("--nsource", dest="nsource",type=int,
    #     help="Number of source tomographic bins",required=False, default=0)
    # parser.add_argument("--nlens", dest="nlens",type=int,
    #     help="Number of lens tomographic bins",required=False, default=0)
    # parser.add_argument("--nobs", dest="nobs",type=int,
    #     help="Number of galaxy observable, e.g. Stellar Mass Function, tomographic bins",required=False, default=0)
    
    # parser.add_argument("--neff_source", dest="NeffFileSource",nargs='*',
    #     help="Neff values file for sources",required=False, default=None, const=None)
    # parser.add_argument("--neff_lens", dest="NeffFileLens",nargs='*',
    #     help="Neff values file for lenses",required=False, default=None, const=None)
    # parser.add_argument("--neff_obs", dest="NeffFileObs",nargs='*',
    #     help="Neff values file for the galaxy observable, e.g, SMF",required=False, default=None, const=None)
    # parser.add_argument("--sigmae", dest="SigmaeFile",nargs='*',
    #     help="sigmae values file",required=False, default=None)

    parser.add_argument("-o", "--outputfile", dest="outputfile",
        help="Full Output file name for the sacc file", metavar="outputfile",required=True)
    parser.add_argument("-p", "--plotdir", dest="plotdir",
        help="Path for output figures", metavar="plotdir",required=False)
    
    # COSEBIs and Psi-stats settings
    # cosmic shear
    parser.add_argument("--nmaxcosebis_ee", dest="nmaxcosebis_ee",type=int,
        help="maximum n for cosebis, always starts at 1",required=False, default=5)
    # GGL
    parser.add_argument("--nmaxcosebis_ne", dest="nmaxcosebis_ne",type=int,
        help="maximum n for cosebis (note this is actually psi-stats), always starts at 1",required=False, default=5)
    # Galaxy clustering
    parser.add_argument("--nmaxcosebis_nn", dest="nmaxcosebis_nn",type=int,
        help="maximum n for cosebis (note this is actually psi-stats), always starts at 1",required=False, default=5)

    # bandpower settings
    # cosmic shear
    parser.add_argument("--nbandpowers_ee", dest="nbandpowers_ee",type=int,
        help="number of bandpower bins",required=False, default=8)
    parser.add_argument("--ellmin_ee", dest="ellmin_ee",type=float,
        help="bandpower ell_min",required=False, default=100)
    parser.add_argument("--ellmax_ee", dest="ellmax_ee",type=float,
        help="bandpower ell_max",required=False, default=1500)
    # GGL
    parser.add_argument("--nbandpowers_ne", dest="nbandpowers_ne",type=int,
        help="number of bandpower bins",required=False, default=8)
    parser.add_argument("--ellmin_ne", dest="ellmin_ne",type=float,
        help="bandpower ell_min",required=False, default=100)
    parser.add_argument("--ellmax_ne", dest="ellmax_ne",type=float,
        help="bandpower ell_max",required=False, default=1500)
    # Galaxy clustering
    parser.add_argument("--nbandpowers_nn", dest="nbandpowers_nn",type=int,
        help="number of bandpower bins",required=False, default=8)
    parser.add_argument("--ellmin_nn", dest="ellmin_nn",type=float,
        help="bandpower ell_min",required=False, default=100)
    parser.add_argument("--ellmax_nn", dest="ellmax_nn",type=float,
        help="bandpower ell_max",required=False, default=1500)

    # Real space settings
    # cosmic shear
    parser.add_argument("--thetamin_ee", dest="thetamin_ee",type=float,
        help="xipm theta_min",required=False, default=0.5)
    parser.add_argument("--thetamax_ee", dest="thetamax_ee",type=float,
        help="xipm theta_max",required=False, default=300)
    parser.add_argument("--ntheta_ee", dest="ntheta_ee",type=int,
        help="number of xipm bins",required=False, default=9)
    # GGL
    parser.add_argument("--thetamin_ne", dest="thetamin_ne",type=float,
        help="gt theta_min",required=False, default=0.5)
    parser.add_argument("--thetamax_ne", dest="thetamax_ne",type=float,
        help="gt theta_max",required=False, default=300)
    parser.add_argument("--ntheta_ne", dest="ntheta_ne",type=int,
        help="number of gt bins",required=False, default=9)
    # Galaxy Clustering
    parser.add_argument("--thetamin_nn", dest="thetamin_nn",type=float,
        help="wt theta_min",required=False, default=0.5)
    parser.add_argument("--thetamax_nn", dest="thetamax_nn",type=float,
        help="wt theta_max",required=False, default=300)
    parser.add_argument("--ntheta_nn", dest="ntheta_nn",type=int,
        help="number of wt bins",required=False, default=9)
    
    args = parser.parse_args()
    
    statistic = args.statistic.replace("_dimless", "").replace("2pcfEB", "2pcf")
    # statistic = args.statistic
    # Folder and file names for nofZ, for the sources it will depend on the blind
    
    # plotdir = args.plotdir
    outputfile = args.outputfile+'.sacc'
    print('Making sacc file:',outputfile, 'for', args.mode,' of', statistic)
    # nsource = args.nsource
    # nlens = args.nlens
    # nobs = args.nobs
    
    sacc_data = sacc.Sacc()
    # sacc_data_no_mbias = sacc.Sacc()
    
    if 'NE' in args.mode or 'NN' in args.mode:
        nlens = len(args.nzlist_lens)
        if nlens==0:
            raise ValueError('At least one lens bin expected!')
        add_nz(sacc_data, args.nzlist_lens, 'lens')
        print('added nz_lens from ', nlens,' files')
        # add_nz(sacc_data_no_mbias, args.nzlist_lens, 'lens')
    
    if 'EE' in args.mode or 'NE' in args.mode:
        nsource = len(args.nzlist_source)
        if nsource == 0:
            raise ValueError('At least one source bin expected!')
        add_nz(sacc_data, args.nzlist_source, 'source')
        print('added nz_source from ', nsource,' files')
        # add_nz(sacc_data_no_mbias, args.nzlist_source, 'source')
    
    if 'OBS' in args.mode:
        nobs = len(args.nzlist_obs)
        if nobs == 0:
            raise ValueError('At least one galaxy observable bin expected!')
        add_nz(sacc_data, args.nzlist_obs, 'obs')
        print('added nz_obs from ', nobs,' files')
        # add_nz(sacc_data_no_mbias, args.nzlist_obs, 'obs')
    
    if statistic == 'cosebis':
        if 'EE' in args.mode:
            nangle_ee = args.nmaxcosebis_ee
            min_ee = args.ellmin_ee
            max_ee = args.ellmax_ee
        if 'NE' in args.mode:
            nangle_ne = args.nmaxcosebis_ne
            min_ne = args.ellmin_ne
            max_ne = args.ellmax_ne
        if 'NN' in args.mode:
            nangle_nn = args.nmaxcosebis_nn
            min_nn = args.ellmin_nn
            max_nn = args.ellmax_nn
    elif statistic == 'bandpowers':
        if 'EE' in args.mode:
            nangle_ee = args.nbandpowers_ee
            min_ee = args.ellmin_ee
            max_ee = args.ellmax_ee
        if 'NE' in args.mode:
            nangle_ne = args.nbandpowers_ne
            min_ne = args.ellmin_ne
            max_ne = args.ellmax_ne
        if 'NN' in args.mode:
            nangle_nn = args.nbandpowers_nn
            min_nn = args.ellmin_nn
            max_nn = args.ellmax_nn
    elif statistic == '2pcf':
        if 'EE' in args.mode:
            nangle_ee = args.ntheta_ee
            min_ee = args.thetamin_ee
            max_ee = args.thetamax_ee
        if 'NE' in args.mode:
            nangle_ne = args.ntheta_ne
            min_ne = args.thetamin_ne
            max_ne = args.thetamax_ne
        if 'NN' in args.mode:
            nangle_nn = args.ntheta_nn
            min_nn = args.thetamin_nn
            max_nn = args.thetamax_nn
    else:
        raise Exception('Unknown statistic!')

    # Read in datavector files based on the mode. 
    if 'NN' in args.mode:
        print('in mode NN. file name is:', args.datavector_nn)
        if args.datavector_nn==None:
            raise ValueError(f'You asked for NN but did not provide the datavector_nn file name!')
        process_2pt_data('NN', nangle_nn, min_nn, max_nn, nlens, nlens, args.datavector_nn,
                             statistic, sacc_data, auto='auto')

    if 'NE' in args.mode:
        print('in mode NE. file name is:', args.datavector_ne)
        if args.datavector_ne==None:
            raise ValueError(f'You asked for NN but did not provide the datavector_ne file name!')
        process_2pt_data('NE', nangle_ne, min_ne, max_ne, nsource, nlens, args.datavector_ne,
                     statistic, sacc_data, auto='all')

    if 'EE' in args.mode:
        print('in mode EE. file name is:', args.datavector_ee)
        if args.datavector_ee==None:
            raise ValueError(f'You asked for NN but did not provide the datavector_ee file name!')
        process_2pt_data('EE', nangle_ee, min_ee, max_ee, nsource, nsource, args.datavector_ee,
                     statistic, sacc_data)

# [MA] this has a different format to the other ones
    if 'OBS' in args.mode:
        if args.datavector_galobs==None:
            raise ValueError(f'You asked for OBS but did not provide the args.datavector_galobs file name!')
        datavector_galobs = args.datavector_galobs
        # [MA] switch this such that it doesn't add the data vector here
        add_1pt_points(sacc_data, datavector_galobs)
        # add_1pt_points(sacc_data_no_mbias, datavector_galobs)
    
    # Read in covariance file and load on sacc
    covariance = np.loadtxt(args.covarianceFile[0])
    sacc_data.add_covariance(covariance)
    # sacc_data_no_mbias.add_covariance(covariance)

    # Save the SACC data to a file
    sacc_data.save_fits(outputfile, overwrite=True)
    # sacc_data_no_mbias.save_fits(f'{outputfile}_no_m_bias.sacc', overwrite=True)
    add_extname_data(outputfile)
    # add_extname_data(f'{outputfile}_no_m_bias.sacc')

    """
    # Plotting
    if not os.path.exists(plotdir):
        os.makedirs(plotdir)
        
    for type in args.mode:
        if type != 'OBS':
            plot_2pt(sacc_data, statistic, type, plotdir)
        if type == 'OBS':
            plot_1pt(sacc_data, plotdir)
    plot_nz(sacc_data, plotdir)
    """


